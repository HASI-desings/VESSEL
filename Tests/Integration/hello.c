/* Tiny Windows console program compiled with mingw-w64 in CI.
   VESSEL's integration job runs it inside a real bottle to prove the launch pipeline end to end,
   and checks that the bottle reports the configured Windows version (Windows 10 by default). */
#include <stdio.h>
#include <windows.h>

typedef LONG (WINAPI *RtlGetVersionFn)(PRTL_OSVERSIONINFOW);

int main(int argc, char **argv) {
    RTL_OSVERSIONINFOW info;
    ZeroMemory(&info, sizeof(info));
    info.dwOSVersionInfoSize = sizeof(info);
    RtlGetVersionFn rtlGetVersion = (RtlGetVersionFn)GetProcAddress(GetModuleHandleA("ntdll.dll"), "RtlGetVersion");
    if (rtlGetVersion) rtlGetVersion(&info);
    printf("Hello from VESSEL! Windows %lu.%lu build %lu\n",
           info.dwMajorVersion, info.dwMinorVersion, info.dwBuildNumber);
    for (int i = 1; i < argc; i++) printf("arg[%d]=%s\n", i, argv[i]);
    fflush(stdout);
    return 0;
}
