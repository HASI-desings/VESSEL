/* Creates a real Direct3D 11 hardware device, as games do at startup.
   Unreal Engine shows "DX11 feature level 10.0 is required" when this fails. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <stdio.h>

int main(void) {
    D3D_FEATURE_LEVEL levels[] = { D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_10_0 };
    ID3D11Device *device = NULL;
    ID3D11DeviceContext *context = NULL;
    D3D_FEATURE_LEVEL got = 0;
    HRESULT hr = D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, levels, 3,
                                   D3D11_SDK_VERSION, &device, &got, &context);
    printf("D3D11CreateDevice hr=0x%08lx feature_level=0x%x\n", (unsigned long)hr, (unsigned)got);
    if (SUCCEEDED(hr) && got >= D3D_FEATURE_LEVEL_10_0) {
        printf("D3D11 OK\n");
        ID3D11DeviceContext_Release(context);
        ID3D11Device_Release(device);
        fflush(stdout);
        return 0;
    }
    fflush(stdout);
    return 1;
}
