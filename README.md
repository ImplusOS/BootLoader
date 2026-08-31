# ImplusOS BootLoader

First-stage boot loader entry points for ImplusOS: a UEFI loader shim
(EDK2 application, `x86_64` and `arm64`) and a legacy-BIOS loader
(`x86_64` only). This is the first code the firmware runs; its only job is
to locate and start the second-stage **[BootManager](https://github.com/ImplusOS/BootManager)**.

This repository is a component of **[ImplusOS](https://github.com/ImplusOS)**,
a hobby operating system with a monolithic kernel, loadable driver modules,
a minimal freestanding C library, and a small graphical userland. It is not
meant to be built in isolation -- it is consumed as a checkout alongside
ImplusOS's other component repositories (see `Docs` for the full
architecture and `ImplusOS/Makefile` for how the pieces are wired together).

## Layout

```
BootLoader/
├── Source/    All source for this component, structure preserved from ImplusOS
└── README.md  This file
```

## Build

Built via ImplusOS's top-level `make edk2_bootloader` (UEFI) target, or
NASM/gcc directly for the BIOS path -- there is no standalone Makefile here
since the EDK2 toolchain invocation is orchestrated from the parent
ImplusOS repository.

## License

MIT, matching the parent [ImplusOS](https://github.com/ImplusOS/ImplusOS) project.
