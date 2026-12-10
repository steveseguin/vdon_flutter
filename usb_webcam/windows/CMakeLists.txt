cmake_minimum_required(VERSION 3.28)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
project(VdoNinjaCamera LANGUAGES C CXX)
set(OBS_SOURCE_DIR "" CACHE PATH "OBS Studio source tree with libdshowcapture")
set(module "${OBS_SOURCE_DIR}/plugins/win-dshow/virtualcam-module")
set(queue "${OBS_SOURCE_DIR}/shared/obs-shared-memory-queue")
set(scale "${OBS_SOURCE_DIR}/shared/obs-tiny-nv12-scale")
set(libdshow "${OBS_SOURCE_DIR}/deps/libdshowcapture")
if(NOT EXISTS "${module}/virtualcam-filter.cpp" OR NOT EXISTS "${libdshow}/src/source/output-filter.cpp")
  message(FATAL_ERROR "Set OBS_SOURCE_DIR to a complete OBS Studio source tree")
endif()
# Keep OBS's own device, preferences, and video mapping independent.
function(customize input output old new)
  file(READ "${input}" source)
  string(FIND "${source}" "${old}" pos)
  if(pos EQUAL -1)
    message(FATAL_ERROR "Unsupported source layout in ${input}")
  endif()
  string(REPLACE "${old}" "${new}" source "${source}")
  file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/${output}" "${source}")
endfunction()
customize("${module}/virtualcam-module.cpp" factory.cpp "OBS Virtual Camera" "VDO.Ninja Camera")
customize("${module}/virtualcam-filter.cpp" filter.cpp "obs-virtualcam.txt" "vdo-ninja-virtualcam.txt")
customize("${CMAKE_CURRENT_BINARY_DIR}/filter.cpp" filter.cpp
  "VCamFilter::VCamFilter() : OutputFilter()"
  "VCamFilter::VCamFilter() : OutputFilter(DShow::VideoFormat::NV12, 1280, 720, 333333)")
customize("${CMAKE_CURRENT_BINARY_DIR}/filter.cpp" filter.cpp "th = std::thread" [=[
    for (int height : {720, 1080, 2160}) {
        for (int fps : {30, 60}) {
            int width = height * 16 / 9;
            for (auto pixel : {VideoFormat::NV12, VideoFormat::I420, VideoFormat::YUY2}) {
                if (width == new_obs_cx && height == new_obs_cy && 10000000 / fps == new_obs_interval) continue;
                if (height == 720 && fps == 30 && pixel == VideoFormat::NV12) continue;
                AddVideoFormat(pixel, width, height, 10000000 / fps);
            }
        }
    }
    th = std::thread]=])
customize("${queue}/shared-memory-queue.c" queue.c "OBSVirtualCamVideo" "VDONinjaUsbCameraVideo1")

add_library(frame_queue STATIC "${CMAKE_CURRENT_BINARY_DIR}/queue.c" "${scale}/tiny-nv12-scale.c")
target_include_directories(frame_queue PUBLIC "${queue}" "${scale}")

add_subdirectory("${libdshow}" libdshow)
add_library(vdo-ninja-camera SHARED "${CMAKE_CURRENT_BINARY_DIR}/factory.cpp"
  "${CMAKE_CURRENT_BINARY_DIR}/filter.cpp" "${module}/sleepto.c" placeholder.cpp camera.def)
target_compile_features(vdo-ninja-camera PRIVATE cxx_std_17)
target_compile_definitions(vdo-ninja-camera PRIVATE UNICODE _UNICODE NOMINMAX)
target_include_directories(vdo-ninja-camera PRIVATE "${module}" "${OBS_SOURCE_DIR}/libobs" "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(vdo-ninja-camera PRIVATE frame_queue libdshowcapture strmiids winmm gdiplus ole32 oleaut32 advapi32 shell32)
add_executable(vdo-ninja-frames frames.cpp usb-link.cpp preview.cpp)
target_compile_features(vdo-ninja-frames PRIVATE cxx_std_17)
target_compile_definitions(vdo-ninja-frames PRIVATE NOMINMAX)
target_link_libraries(vdo-ninja-frames PRIVATE frame_queue cfgmgr32 user32 gdi32)
