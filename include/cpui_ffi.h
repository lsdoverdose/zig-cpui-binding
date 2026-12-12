#ifndef CPUI_ZIG_FFI_H
#define CPUI_ZIG_FFI_H

#include <stddef.h>
#include <stdint.h>

/* Private ABI: all frame handles are non-owning and valid only in their synchronous callback. */
typedef struct CpuiFrame CpuiFrame;
typedef uint32_t CpuiStatus;

#define CPUI_OK 0u
#define CPUI_INVALID_ARGUMENT 1u
#define CPUI_INVALID_UTF8 2u
#define CPUI_OUT_OF_MEMORY 3u
#define CPUI_INVALID_SCOPE 4u
#define CPUI_RUN_FAILED 5u
#define CPUI_CALLBACK_FAILED 6u
#define CPUI_PANIC 7u

/* A borrowed UTF-8 range. ptr may be null only when len is zero. */
typedef struct {
    const uint8_t *ptr;
    size_t len;
} CpuiString;

/* User data may be null. Neither callback nor data is retained after its owning call. */
typedef CpuiStatus (*CpuiRender)(void *context, CpuiFrame *frame);
/* Called on edit only. The input bytes expire when the sink returns. Do not reenter the UI. */
typedef CpuiStatus (*CpuiTextSink)(void *context, CpuiString text);

#define CPUI_APPEARANCE_SYSTEM 0u
#define CPUI_APPEARANCE_LIGHT 1u
#define CPUI_APPEARANCE_DARK 2u

typedef struct {
    CpuiString title;
    float width;
    float height;
    uint8_t appearance;
} CpuiWindowOptions;

#define CPUI_AXIS_AUTO 0u
#define CPUI_AXIS_FILL 1u
#define CPUI_AXIS_FIXED 2u

typedef struct {
    float value;
    uint8_t kind;
} CpuiAxisSize;

#define CPUI_ALIGN_DEFAULT 0u
#define CPUI_ALIGN_START 1u
#define CPUI_ALIGN_CENTER 2u
#define CPUI_ALIGN_END 3u

#define CPUI_ROW 0u
#define CPUI_COLUMN 1u
#define CPUI_SCROLL 2u

typedef struct {
    float padding;
    float gap;
    CpuiAxisSize width;
    CpuiAxisSize height;
    uint8_t align;
    uint8_t justify;
} CpuiLayoutOptions;

#define CPUI_TEXT 0u
#define CPUI_HEADING 1u

#define CPUI_BUTTON_DEFAULT 0u
#define CPUI_BUTTON_PRIMARY 1u
#define CPUI_BUTTON_OUTLINE 2u
#define CPUI_BUTTON_GHOST 3u
#define CPUI_BUTTON_DANGER 4u

typedef struct {
    uint8_t variant;
    uint8_t disabled;
} CpuiButtonOptions;

typedef struct {
    CpuiString placeholder;
    uint8_t disabled;
    uint8_t multiline;
    uint8_t autofocus;
} CpuiTextInputOptions;

/* step == 0.0 uses CPUI's default step. */
typedef struct {
    double min;
    double max;
    double step;
    uint8_t disabled;
} CpuiSliderOptions;

typedef struct {
    const CpuiString *ptr;
    size_t len;
} CpuiStringSlice;

typedef struct {
    uint8_t disabled;
} CpuiSelectOptions;

#define CPUI_CLICKED (1u << 0)
#define CPUI_DOUBLE_CLICKED (1u << 1)
#define CPUI_SECONDARY_CLICKED (1u << 2)
#define CPUI_MIDDLE_CLICKED (1u << 3)
#define CPUI_HOVERED (1u << 4)
#define CPUI_PRESSED (1u << 5)
#define CPUI_CHANGED (1u << 6)
#define CPUI_SUBMITTED (1u << 7)
#define CPUI_LOST_FOCUS (1u << 8)
#define CPUI_RELEASED (1u << 9)

typedef struct {
    float x;
    float y;
    float width;
    float height;
    uint16_t flags;
} CpuiResponse;

/* Output pointers must be non-null, writable and aligned; outputs are valid on success only. */
CpuiStatus cpui_ffi_run(CpuiWindowOptions options, void *context, CpuiRender render);
CpuiStatus cpui_ffi_quit(CpuiFrame *frame);
CpuiStatus cpui_ffi_request_repaint(CpuiFrame *frame);
CpuiStatus cpui_ffi_set_title(CpuiFrame *frame, CpuiString title);
CpuiStatus cpui_ffi_set_appearance(CpuiFrame *frame, uint8_t appearance);
CpuiStatus cpui_ffi_layout(CpuiFrame *frame, uint8_t kind, CpuiLayoutOptions options,
                           void *context, CpuiRender render);
CpuiStatus cpui_ffi_key(CpuiFrame *frame, uint64_t key, void *context, CpuiRender render);
CpuiStatus cpui_ffi_label(CpuiFrame *frame, uint8_t kind, CpuiString text);
CpuiStatus cpui_ffi_button(CpuiFrame *frame, CpuiString text, CpuiButtonOptions options,
                           CpuiResponse *response);
CpuiStatus cpui_ffi_checkbox(CpuiFrame *frame, CpuiString text, uint8_t *checked,
                             CpuiResponse *response);
CpuiStatus cpui_ffi_slider(CpuiFrame *frame, double *value, CpuiSliderOptions options,
                           CpuiResponse *response);
CpuiStatus cpui_ffi_select(CpuiFrame *frame, size_t *selected, CpuiStringSlice labels,
                           CpuiSelectOptions options, CpuiResponse *response);
CpuiStatus cpui_ffi_progress(CpuiFrame *frame, double fraction);
CpuiStatus cpui_ffi_spacer(CpuiFrame *frame);
CpuiStatus cpui_ffi_separator(CpuiFrame *frame);

typedef struct {
    void *context;
    CpuiTextSink write;
} CpuiTextOutput;

CpuiStatus cpui_ffi_text_input(CpuiFrame *frame, CpuiString current, CpuiTextInputOptions options,
                               CpuiTextOutput output, CpuiResponse *response);

#endif
