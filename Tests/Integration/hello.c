/* Tiny Windows console program compiled with mingw-w64 in CI.
   VESSEL's integration job runs it inside a real bottle to prove the launch pipeline end to end. */
#include <stdio.h>
#include <windows.h>

int main(void) {
    OSVERSIONINFOA info;
    ZeroMemory(&info, sizeof(info));
    info.dwOSVersionInfoSize = sizeof(info);
    GetVersionExA(&info);
    printf("Hello from VESSEL! Windows %lu.%lu build %lu\n",
           info.dwMajorVersion, info.dwMinorVersion, info.dwBuildNumber);
    fflush(stdout);
    return 0;
}
