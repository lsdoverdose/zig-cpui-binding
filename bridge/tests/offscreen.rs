//! Drive the actual widget bridge without a desktop display server.

use std::ffi::c_void;

use cpui::accesskit::Role;
use cpui::{App, Context, Key, Offscreen, Theme, Ui};

use crate::abi::*;
use crate::app::cpui_ffi_set_appearance;
use crate::frame::{CpuiFrame, FrameState, render_frame};
use crate::layout::{cpui_ffi_key, cpui_ffi_layout};
use crate::text_input::cpui_ffi_text_input;
use crate::widgets::{
    cpui_ffi_button, cpui_ffi_checkbox, cpui_ffi_progress, cpui_ffi_select, cpui_ffi_separator,
    cpui_ffi_slider, cpui_ffi_spacer,
};

#[derive(Default)]
struct Fixture {
    clicks: usize,
    edits: usize,
    checked: u8,
    text: String,
    edit_status: CpuiStatus,
    ancestor_status: CpuiStatus,
    button: CpuiResponse,
}

struct Child<'a> {
    fixture: &'a mut Fixture,
    parent: *mut CpuiFrame,
}

unsafe extern "C" fn draw(context: *mut c_void, frame: *mut CpuiFrame) -> CpuiStatus {
    let fixture = unsafe { &mut *context.cast::<Fixture>() };
    let mut child = Child {
        fixture,
        parent: frame,
    };
    let axis = CpuiAxisSize {
        value: 0.0,
        kind: 0,
    };
    let options = CpuiLayoutOptions {
        padding: 12.0,
        gap: 8.0,
        width: axis,
        height: axis,
        align: 0,
        justify: 0,
    };
    let status =
        unsafe { cpui_ffi_layout(frame, 1, options, (&raw mut child).cast(), Some(draw_child)) };
    if status != CPUI_OK {
        return status;
    }
    // The parent must be usable again after the layout callback.
    unsafe { cpui_ffi_key(frame, 42, context, Some(draw_separator)) }
}

unsafe extern "C" fn draw_child(context: *mut c_void, frame: *mut CpuiFrame) -> CpuiStatus {
    let child = unsafe { &mut *context.cast::<Child<'_>>() };
    child.fixture.ancestor_status = unsafe { cpui_ffi_spacer(child.parent) };
    status(draw_widgets(child.fixture, frame))
}

fn draw_widgets(fixture: &mut Fixture, frame: *mut CpuiFrame) -> BridgeResult {
    let options = CpuiButtonOptions {
        variant: 1,
        disabled: 0,
    };
    callback_status(unsafe {
        cpui_ffi_button(frame, "Increment".into(), options, &raw mut fixture.button)
    })?;
    fixture.clicks += usize::from(fixture.button.flags & CPUI_CLICKED != 0);
    let mut response = CpuiResponse::default();
    callback_status(unsafe {
        cpui_ffi_checkbox(
            frame,
            "Toggle".into(),
            &raw mut fixture.checked,
            &raw mut response,
        )
    })?;
    let options = CpuiTextInputOptions {
        placeholder: "Type here".into(),
        disabled: 0,
        multiline: 0,
        autofocus: 0,
    };
    let output = CpuiTextOutput {
        context: (fixture as *mut Fixture).cast(),
        write: Some(write_text),
    };
    callback_status(unsafe {
        cpui_ffi_text_input(
            frame,
            fixture.text.as_str().into(),
            options,
            output,
            &raw mut response,
        )
    })
}

unsafe extern "C" fn draw_separator(_: *mut c_void, frame: *mut CpuiFrame) -> CpuiStatus {
    unsafe { cpui_ffi_separator(frame) }
}

unsafe extern "C" fn write_text(context: *mut c_void, bytes: CpuiString) -> CpuiStatus {
    let fixture = unsafe { &mut *context.cast::<Fixture>() };
    if fixture.edit_status != CPUI_OK {
        return fixture.edit_status;
    }
    match unsafe { bytes.as_str() } {
        Ok(text) => {
            // Replace, rather than grow, to also exercise invalidation of the old input allocation.
            fixture.text = text.to_owned();
            fixture.edits += 1;
            CPUI_OK
        }
        Err(code) => code,
    }
}

struct TestApp {
    frame: FrameState,
    fixture: Fixture,
    result: BridgeResult,
}

impl App for TestApp {
    fn ui(&mut self, ui: &mut Ui<'_>) {
        if self.result.is_ok() {
            self.result = render_frame(ui, &self.frame, (&raw mut self.fixture).cast(), draw);
        }
    }
}

struct Driver {
    target: Offscreen,
    context: Context,
    app: TestApp,
}

impl Driver {
    fn new() -> Self {
        let theme = Theme {
            motion: 0.0,
            ..Theme::light()
        };
        let mut driver = Self {
            target: Offscreen::new(300.0, 180.0, 1.0).unwrap(),
            context: Context::new(theme),
            app: TestApp {
                frame: FrameState::default(),
                fixture: Fixture::default(),
                result: Ok(()),
            },
        };
        driver.frame();
        driver
    }

    fn frame(&mut self) {
        self.context.frame(&mut self.target, &mut self.app);
    }

    fn click(&mut self, role: Role) {
        let position = self
            .context
            .accessibility()
            .nodes
            .into_iter()
            .find_map(|(_, node)| {
                if node.role() != role {
                    return None;
                }
                node.bounds()
                    .map(|r| (((r.x0 + r.x1) / 2.0) as f32, ((r.y0 + r.y1) / 2.0) as f32))
            });
        self.context.input.pointer = Some(position.expect("widget bounds"));
        self.context.input.pressed = true;
        self.context.input.down = true;
        self.frame();
        self.context.input.released = true;
        self.context.input.down = false;
        self.frame();
    }
}

#[test]
fn click_is_not_replayed_and_parent_scope_is_protected() {
    let mut driver = Driver::new();
    assert_eq!(driver.app.fixture.ancestor_status, CPUI_INVALID_SCOPE);
    driver.click(Role::Button);
    driver.frame();
    assert_eq!(driver.app.result, Ok(()));
    assert_eq!(driver.app.fixture.clicks, 1);
    assert!(driver.app.fixture.button.width > 0.0);
    driver.click(Role::CheckBox);
    assert_eq!(driver.app.fixture.checked, 1);
}

#[test]
fn edited_utf8_is_returned_once() {
    let mut driver = Driver::new();
    driver.click(Role::TextInput);
    driver.context.input.text.push_str("你好 Zig");
    driver.frame();
    driver.frame();
    assert_eq!(driver.app.result, Ok(()));
    assert_eq!(driver.app.fixture.text, "你好 Zig");
    assert_eq!(driver.app.fixture.edits, 1);
}

#[test]
fn failing_text_sink_preserves_input_and_propagates_status_through_nested_scopes() {
    let mut driver = Driver::new();
    driver.app.fixture.text = "Original".to_owned();
    driver.click(Role::TextInput);
    driver.app.fixture.edit_status = CPUI_OUT_OF_MEMORY;
    driver.context.input.text.push_str("新");
    driver.frame();
    assert_eq!(driver.app.result, Err(CPUI_OUT_OF_MEMORY));
    assert_eq!(driver.app.fixture.text, "Original");
    assert_eq!(driver.app.fixture.edits, 0);
}

#[derive(Default)]
struct ControlsFixture {
    slider_value: f64,
    selected: usize,
    slider_response: CpuiResponse,
    select_response: CpuiResponse,
}

unsafe extern "C" fn draw_controls(context: *mut c_void, frame: *mut CpuiFrame) -> CpuiStatus {
    let options = CpuiLayoutOptions {
        padding: 8.0,
        gap: 8.0,
        width: CpuiAxisSize {
            value: 0.0,
            kind: 1,
        },
        height: CpuiAxisSize {
            value: 180.0,
            kind: 2,
        },
        align: 0,
        justify: 0,
    };
    unsafe { cpui_ffi_layout(frame, 2, options, context, Some(draw_controls_inner)) }
}

unsafe extern "C" fn draw_controls_inner(
    context: *mut c_void,
    frame: *mut CpuiFrame,
) -> CpuiStatus {
    let fixture = unsafe { &mut *context.cast::<ControlsFixture>() };
    let slider_opts = CpuiSliderOptions {
        min: 0.0,
        max: 10.0,
        step: 2.0,
        disabled: 0,
    };
    let st = unsafe {
        cpui_ffi_slider(
            frame,
            &raw mut fixture.slider_value,
            slider_opts,
            &raw mut fixture.slider_response,
        )
    };
    if st != CPUI_OK {
        return st;
    }
    let labels = [
        CpuiString::from("System"),
        CpuiString::from("Light"),
        CpuiString::from("Dark"),
    ];
    let slice = CpuiStringSlice {
        ptr: labels.as_ptr(),
        len: labels.len(),
    };
    let st = unsafe {
        cpui_ffi_select(
            frame,
            &raw mut fixture.selected,
            slice,
            CpuiSelectOptions { disabled: 0 },
            &raw mut fixture.select_response,
        )
    };
    if st != CPUI_OK {
        return st;
    }
    if fixture.select_response.flags & CPUI_CHANGED != 0 {
        let st = unsafe { cpui_ffi_set_appearance(frame, fixture.selected as u8) };
        if st != CPUI_OK {
            return st;
        }
    }
    unsafe { cpui_ffi_progress(frame, fixture.slider_value / 10.0) }
}

struct ControlsApp {
    frame: FrameState,
    fixture: ControlsFixture,
    result: BridgeResult,
}

impl App for ControlsApp {
    fn ui(&mut self, ui: &mut Ui<'_>) {
        if self.result.is_ok() {
            self.result = render_frame(
                ui,
                &self.frame,
                (&raw mut self.fixture).cast(),
                draw_controls,
            );
        }
    }
}

fn click_point<A: App>(
    context: &mut Context,
    target: &mut Offscreen,
    app: &mut A,
    point: (f32, f32),
) {
    context.input.pointer = Some(point);
    context.input.pressed = true;
    context.input.down = true;
    context.frame(target, app);
    context.input.released = true;
    context.input.down = false;
    context.frame(target, app);
}

fn node_center(context: &Context, role: Role, label: Option<&str>) -> (f32, f32) {
    context
        .accessibility()
        .nodes
        .into_iter()
        .find_map(|(_, node)| {
            let role_ok = node.role() == role;
            let label_ok = label.is_none_or(|expected| node.label() == Some(expected));
            (role_ok && label_ok).then(|| node.bounds()).flatten()
        })
        .map(|r| (((r.x0 + r.x1) / 2.0) as f32, ((r.y0 + r.y1) / 2.0) as f32))
        .expect("accessible widget bounds")
}

#[test]
fn controls_drive_scroll_slider_select_and_progress() {
    let theme = Theme {
        motion: 0.0,
        ..Theme::light()
    };
    let mut target = Offscreen::new(300.0, 200.0, 1.0).unwrap();
    let mut context = Context::new(theme);
    let mut app = ControlsApp {
        frame: FrameState::default(),
        fixture: ControlsFixture {
            slider_value: 2.0,
            selected: 0,
            ..Default::default()
        },
        result: Ok(()),
    };
    context.frame(&mut target, &mut app);
    assert_eq!(app.result, Ok(()));
    assert!(app.fixture.slider_response.width > 0.0);
    assert!(app.fixture.select_response.width > 0.0);

    let slider_pos = node_center(&context, Role::Slider, None);
    click_point(&mut context, &mut target, &mut app, slider_pos);
    let after_click = app.fixture.slider_value;
    context.input.keys.push(Key::Right);
    context.frame(&mut target, &mut app);
    assert!(app.fixture.slider_value >= after_click);

    let sr = app.fixture.select_response;
    click_point(
        &mut context,
        &mut target,
        &mut app,
        (sr.x + sr.width / 2.0, sr.y + sr.height / 2.0),
    );
    let option_pos = node_center(&context, Role::ListBoxOption, Some("Light"));
    click_point(&mut context, &mut target, &mut app, option_pos);
    assert_eq!(app.result, Ok(()));
    assert_eq!(app.fixture.selected, 1);
}
