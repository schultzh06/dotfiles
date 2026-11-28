fwsetup.efi: fwsetup.c
	clang --target=x86_64-unknown-windows -ffreestanding -fshort-wchar -mno-red-zone \
		-fno-stack-protector -mno-stack-arg-probe -O2 -Wall -nostdlib -fuse-ld=lld-link \
		-Wl,-entry:efi_main -Wl,-subsystem:efi_application -o $@ $<

clean:
	rm -f fwsetup.efi fwsetup.lib
