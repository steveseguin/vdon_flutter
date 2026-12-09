#include <windows.h>
#include <initguid.h>
#include <usbiodef.h>
#include <usbioctl.h>
#include <cfgmgr32.h>
#include <cwchar>
#include <cstdio>
#include <vector>

// Match the physical USB device, then query its port on its immediate parent hub.
// A controller's advertised speed can differ from the speed of this connection.
static const char *port_speed(DEVINST device)
{
    DEVINST parent;
    wchar_t hub[MAX_DEVICE_ID_LEN];
    ULONG port = 0, length = sizeof(port), type;
    if (CM_Get_Parent(&parent, device, 0) != CR_SUCCESS ||
        CM_Get_Device_IDW(parent, hub, MAX_DEVICE_ID_LEN, 0) != CR_SUCCESS ||
        CM_Get_DevNode_Registry_PropertyW(device, CM_DRP_ADDRESS, &type, &port, &length, 0) != CR_SUCCESS ||
        type != REG_DWORD || !port) return nullptr;
    ULONG size = 0;
    if (CM_Get_Device_Interface_List_SizeW(&size, (LPGUID)&GUID_DEVINTERFACE_USB_HUB, hub,
        CM_GET_DEVICE_INTERFACE_LIST_PRESENT) != CR_SUCCESS || size < 2) return nullptr;
    std::vector<wchar_t> paths(size);
    if (CM_Get_Device_Interface_ListW((LPGUID)&GUID_DEVINTERFACE_USB_HUB, hub, paths.data(), size,
        CM_GET_DEVICE_INTERFACE_LIST_PRESENT) != CR_SUCCESS) return nullptr;
    HANDLE handle = CreateFileW(paths.data(), GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                nullptr, OPEN_EXISTING, 0, nullptr);
    if (handle == INVALID_HANDLE_VALUE) return nullptr;
    USB_NODE_CONNECTION_INFORMATION_EX_V2 v2 = {};
    v2.ConnectionIndex = port;
    v2.Length = sizeof(v2);
    v2.SupportedUsbProtocols.Usb300 = 1;
    DWORD count = 0;
    const char *speed = nullptr;
    if (DeviceIoControl(handle, IOCTL_USB_GET_NODE_CONNECTION_INFORMATION_EX_V2, &v2, sizeof(v2),
                        &v2, sizeof(v2), &count, nullptr)) {
        if (v2.Flags.DeviceIsOperatingAtSuperSpeedPlusOrHigher) speed = "super-plus";
        else if (v2.Flags.DeviceIsOperatingAtSuperSpeedOrHigher) speed = "super";
    }
    if (!speed) {
        std::vector<BYTE> bytes(sizeof(USB_NODE_CONNECTION_INFORMATION_EX) + 32 * sizeof(USB_PIPE_INFO));
        auto *info = reinterpret_cast<PUSB_NODE_CONNECTION_INFORMATION_EX>(bytes.data());
        info->ConnectionIndex = port;
        if (DeviceIoControl(handle, IOCTL_USB_GET_NODE_CONNECTION_INFORMATION_EX, info, (DWORD)bytes.size(),
            info, (DWORD)bytes.size(), &count, nullptr) && info->ConnectionStatus == DeviceConnected) {
            if (info->Speed == UsbHighSpeed) speed = "high";
            else if (info->Speed == UsbFullSpeed) speed = "full";
            else if (info->Speed == UsbLowSpeed) speed = "low";
        }
    }
    CloseHandle(handle);
    return speed;
}

int print_usb_speed(const wchar_t *serial)
{
    ULONG size = 0;
    const ULONG flags = CM_GETIDLIST_FILTER_ENUMERATOR | CM_GETIDLIST_FILTER_PRESENT;
    if (CM_Get_Device_ID_List_SizeW(&size, L"USB", flags) != CR_SUCCESS) return 1;
    std::vector<wchar_t> ids(size);
    if (CM_Get_Device_ID_ListW(L"USB", ids.data(), size, flags) != CR_SUCCESS) return 1;
    for (wchar_t *id = ids.data(); *id; id += wcslen(id) + 1) {
        wchar_t *suffix = wcsrchr(id, L'\\');
        if (!suffix || _wcsicmp(suffix + 1, serial)) continue;
        DEVINST device;
        if (CM_Locate_DevNodeW(&device, id, CM_LOCATE_DEVNODE_NORMAL) == CR_SUCCESS) {
            const char *speed = port_speed(device);
            if (speed) { puts(speed); return 0; }
        }
    }
    return 1;
}
