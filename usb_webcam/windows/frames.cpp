#include <windows.h>
#include <cstdio>
#include <cstdint>
#include <vector>
#include <fcntl.h>
#include <io.h>
#include "shared-memory-queue.h"

int print_usb_speed(const wchar_t *serial);
int show_camera_preview();

int wmain(int argc, wchar_t **argv) {
    if (argc == 2 && !wcscmp(argv[1], L"--preview")) return show_camera_preview();
    if (argc == 3 && !wcscmp(argv[1], L"--link")) return print_usb_speed(argv[2]);
    int height = 720, fps = 30;
    if (argc != 1) {
        if (argc != 3) return 2;
        height = _wtoi(argv[1]);
        fps = _wtoi(argv[2]);
        if ((height != 720 && height != 1080 && height != 2160) || (fps != 30 && fps != 60)) return 2;
    }
    const uint32_t width = height * 16 / 9;
    const uint64_t frameInterval = 10000000 / fps;
    _setmode(_fileno(stdin), _O_BINARY);
    std::vector<uint8_t> frame(width * height * 3 / 2);
    auto *queue = video_queue_create(width, height, frameInterval);
    if (!queue) {
        std::fputs("Camera video mapping is already in use or unavailable.\n", stderr);
        return 1;
    }
    uint8_t *planes[] = {frame.data(), frame.data() + width * height};
    uint32_t strides[] = {width, width};
    unsigned long long count = 0;
    while (std::fread(frame.data(), 1, frame.size(), stdin) == frame.size()) {
        const uint64_t timestamp = GetTickCount64() * 10000;
        video_queue_write(queue, planes, strides, timestamp);
        if (++count == 1 || count % 15 == 0) std::fputs("frame\n", stderr);
    }
    video_queue_close(queue);
    std::fprintf(stderr, "Camera received %llu frames.\n", count);
    return count ? 0 : 1;
}
