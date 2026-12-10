#include <windows.h>
#include <algorithm>
#include <cstdint>
#include <vector>
#include "shared-memory-queue.h"
#include "tiny-nv12-scale.h"

namespace {
constexpr int width = 480, height = 270;
std::vector<uint8_t> yuy2(width * height * 2);
std::vector<uint8_t> bgr(width * height * 3);
bool have_frame = false;

bool read_preview() {
    // A briefly held read-only mapping lets the publisher change format or restart.
    auto *queue = video_queue_open();
    if (!queue) return false;
    bool fresh = false;
    if (video_queue_state(queue) == SHARED_QUEUE_STATE_READY) {
        uint32_t w, h;
        uint64_t interval, timestamp;
        video_queue_get_info(queue, &w, &h, &interval);
        if ((h == 720 || h == 1080 || h == 2160) && w == h * 16 / 9) {
            nv12_scale_t scale;
            nv12_scale_init(&scale, TARGET_FORMAT_YUY2, width, height, w, h);
            if (video_queue_read(queue, &scale, yuy2.data(), &timestamp))
                fresh = GetTickCount64() - timestamp / 10000 < 1200;
        }
    }
    video_queue_close(queue);
    if (!fresh) return false;
    // Convert the scaled HD video to a top-down Windows BGR bitmap.
    auto *out = bgr.data();
    for (size_t p = 0; p < yuy2.size(); p += 4) {
        const int u = yuy2[p + 1] - 128, v = yuy2[p + 3] - 128;
        for (size_t i : {p, p + 2}) {
            const int y = 298 * (yuy2[i] - 16) + 128;
            *out++ = static_cast<uint8_t>(std::clamp((y + 541*u) >> 8, 0, 255));
            *out++ = static_cast<uint8_t>(std::clamp((y - 55*u - 136*v) >> 8, 0, 255));
            *out++ = static_cast<uint8_t>(std::clamp((y + 459*v) >> 8, 0, 255));
        }
    }
    return true;
}

LRESULT CALLBACK window_proc(HWND window, UINT message, WPARAM wp, LPARAM lp) {
    switch (message) {
    case WM_TIMER:
        if (!IsIconic(window)) {
            const bool previous = have_frame;
            have_frame = read_preview();
            if (have_frame || previous) InvalidateRect(window, nullptr, FALSE);
        }
        return 0;
    case WM_PAINT: {
        PAINTSTRUCT paint;
        HDC dc = BeginPaint(window, &paint);
        RECT rect;
        GetClientRect(window, &rect);
        FillRect(dc, &rect, static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH)));
        if (have_frame) {
            const int w = std::min<int>(rect.right, rect.bottom * width / height);
            const int h = w * height / width;
            BITMAPINFO bitmap{};
            auto &info = bitmap.bmiHeader;
            info.biSize = sizeof(info);
            info.biWidth = width;
            info.biHeight = -height;
            info.biPlanes = 1;
            info.biBitCount = 24;
            info.biCompression = BI_RGB;
            StretchDIBits(dc, (rect.right-w)/2, (rect.bottom-h)/2, w, h,
                          0, 0, width, height, bgr.data(), &bitmap, DIB_RGB_COLORS, SRCCOPY);
        } else {
            SetBkMode(dc, TRANSPARENT);
            SetTextColor(dc, RGB(238,238,238));
            DrawTextW(dc, L"Waiting for camera", -1, &rect, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
        }
        EndPaint(window, &paint);
        return 0;
    }
    case WM_DESTROY:
        PostQuitMessage(0);
        return 0;
    default:
        return DefWindowProcW(window, message, wp, lp);
    }
}
}

int show_camera_preview() {
    SetProcessDPIAware();
    WNDCLASSW cls{};
    cls.lpfnWndProc = window_proc;
    cls.hInstance = GetModuleHandleW(nullptr);
    cls.hCursor = LoadCursor(nullptr, IDC_ARROW);
    cls.lpszClassName = L"VDONinjaCameraPreview";
    if (!RegisterClassW(&cls)) return 1;
    HWND window = CreateWindowW(cls.lpszClassName, L"VDO.Ninja Camera Preview", WS_OVERLAPPEDWINDOW,
                                CW_USEDEFAULT, CW_USEDEFAULT, 640, 400, nullptr, nullptr, cls.hInstance, nullptr);
    if (!window || !SetTimer(window, 1, 100, nullptr)) return 1;
    ShowWindow(window, SW_SHOW);
    MSG msg;
    BOOL result;
    while ((result = GetMessageW(&msg, nullptr, 0, 0)) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    return result < 0 ? 1 : 0;
}
