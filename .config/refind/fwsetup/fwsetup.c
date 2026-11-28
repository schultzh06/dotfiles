// fwsetup.efi: reboot into the firmware setup UI (rEFInd's third big entry).
// Sets EFI_OS_INDICATIONS_BOOT_TO_FW_UI in OsIndications and cold-resets,
// the same thing `systemctl reboot --firmware-setup` does.
// Freestanding, no gnu-efi: only the few UEFI table fields it touches.
// Build: make -C ~/.config/refind/fwsetup   (clang + lld-link)

typedef unsigned long long UINT64;
typedef unsigned int UINT32;
typedef unsigned short CHAR16;
typedef unsigned char UINT8;
typedef UINT64 UINTN;
typedef UINTN EFI_STATUS;
typedef void *EFI_HANDLE;

#define EFIAPI __attribute__((ms_abi))
#define EFI_SUCCESS 0
#define EFI_VARIABLE_NON_VOLATILE 0x1
#define EFI_VARIABLE_BOOTSERVICE_ACCESS 0x2
#define EFI_VARIABLE_RUNTIME_ACCESS 0x4
#define EFI_OS_INDICATIONS_BOOT_TO_FW_UI 0x1ULL
#define EfiResetCold 0

typedef struct { UINT32 a; unsigned short b, c; UINT8 d[8]; } EFI_GUID;
typedef struct { UINT64 Signature; UINT32 Revision, HeaderSize, CRC32, Reserved; } EFI_TABLE_HEADER;

typedef struct SIMPLE_TEXT_OUTPUT {
    void *Reset;
    EFI_STATUS (EFIAPI *OutputString)(struct SIMPLE_TEXT_OUTPUT *, CHAR16 *);
} SIMPLE_TEXT_OUTPUT;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    void *GetTime, *SetTime, *GetWakeupTime, *SetWakeupTime;
    void *SetVirtualAddressMap, *ConvertPointer;
    EFI_STATUS (EFIAPI *GetVariable)(CHAR16 *, EFI_GUID *, UINT32 *, UINTN *, void *);
    void *GetNextVariableName;
    EFI_STATUS (EFIAPI *SetVariable)(CHAR16 *, EFI_GUID *, UINT32, UINTN, void *);
    void *GetNextHighMonotonicCount;
    void (EFIAPI *ResetSystem)(UINT32, EFI_STATUS, UINTN, void *);
} EFI_RUNTIME_SERVICES;

typedef struct {
    EFI_TABLE_HEADER Hdr;
    CHAR16 *FirmwareVendor;
    UINT32 FirmwareRevision;
    EFI_HANDLE ConsoleInHandle;
    void *ConIn;
    EFI_HANDLE ConsoleOutHandle;
    SIMPLE_TEXT_OUTPUT *ConOut;
    EFI_HANDLE StandardErrorHandle;
    SIMPLE_TEXT_OUTPUT *StdErr;
    EFI_RUNTIME_SERVICES *RuntimeServices;
    struct {
        EFI_TABLE_HEADER Hdr;
        void *f[28];  // RaiseTPL .. CheckEvent (13), InstallProtocolInterface .. InstallConfigurationTable (9),
                      // LoadImage, StartImage, Exit, UnloadImage, ExitBootServices, GetNextMonotonicCount (6)
        EFI_STATUS (EFIAPI *Stall)(UINTN);
    } *BootServices;
} EFI_SYSTEM_TABLE;

static EFI_GUID global = {0x8BE4DF61, 0x93CA, 0x11D2, {0xAA, 0x0D, 0x00, 0xE0, 0x98, 0x03, 0x2B, 0x8C}};

// An absolute pointer, so lld emits a .reloc section. Without one the image
// is only loadable at its 0x140000000 preferred base and firmware LoadImage
// (and rEFInd's loader check) rejects it.
static CHAR16 *volatile unsupported_msg = L"fwsetup: firmware does not support boot-to-setup\r\n";

// rEFInd's loader check reads a fixed-size header block and rejects files
// shorter than that, so pad the image with real section data (not trailing
// bytes, which would sit outside what sbctl signs).
__attribute__((used)) static const UINT8 pad[16384] = {1};

EFI_STATUS EFIAPI efi_main(EFI_HANDLE image, EFI_SYSTEM_TABLE *st) {
    (void)image;
    EFI_RUNTIME_SERVICES *rt = st->RuntimeServices;
    UINT64 supported = 0, ind = 0;
    UINTN size = sizeof supported;
    UINT32 attr = 0;

    if (rt->GetVariable(L"OsIndicationsSupported", &global, &attr, &size, &supported) != EFI_SUCCESS
        || !(supported & EFI_OS_INDICATIONS_BOOT_TO_FW_UI)) {
        st->ConOut->OutputString(st->ConOut, unsupported_msg);
        st->BootServices->Stall(3000000);
        return 3;  // EFI_UNSUPPORTED (low bits; rEFInd just returns to its menu)
    }
    size = sizeof ind;
    if (rt->GetVariable(L"OsIndications", &global, &attr, &size, &ind) != EFI_SUCCESS)
        ind = 0;
    ind |= EFI_OS_INDICATIONS_BOOT_TO_FW_UI;
    rt->SetVariable(L"OsIndications", &global,
                    EFI_VARIABLE_NON_VOLATILE | EFI_VARIABLE_BOOTSERVICE_ACCESS | EFI_VARIABLE_RUNTIME_ACCESS,
                    sizeof ind, &ind);
    rt->ResetSystem(EfiResetCold, EFI_SUCCESS, 0, 0);
    return EFI_SUCCESS;
}
