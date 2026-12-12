# KTX external build

Pins the official KTX-Software 4.4.2 stable release and verifies its SHA-256 archive.
The previous checkout followed a 5.0.0 release candidate; the formula uses the
stable public KTX1/KTX2 and OpenGL-upload APIs used by ca2. Legacy wrappers live
in `_collection/`; the upstream checkout is preserved under the sibling
operating_system/external_build/.legacy directory.

In a Visual Studio developer command prompt:
```
cmake --preset windows-release
cmake --build --preset windows-release
```
Use windows-debug for Debug. The ktx_build target downloads, configures, builds,
installs and stages the SDK; imported ktx / KTX::ktx / ktx::ktx expose its shared
library. KTX_JOBS controls the actual nested Ninja build's parallelism.

Declare `externalize_build graphics3d/ktx` in a consumer's `_port.txt`.
KTX1, KTX2, transcoding, encoding and OpenGL upload remain enabled. Vulkan upload,
OpenCL, tools, tests, docs, Python/Java bindings and load-test apps are disabled.
No unported runtime dependency is introduced. Git for Windows Bash is required
by upstream configuration; generated version headers and export lists are kept
in the build tree, with no changes to downloaded upstream sources.

Verified sources are shared at sibling operating_system/external_build/ktx.
Generated files use .build/ktx/<toolchain>/<arch>/<config>/formula/build beneath
that root. A source-preparation lock avoids re-extracting sources across profiles.
The installed SDK stages into storage-windows/<arch>/<config>: include/,
library/ktx.lib, binary/ktx.dll and Debug binary/ktx.pdb.
Debug uses /MDd /Zi and /DEBUG; Release uses /MD /O2. The DLL name in the import
library is normalized together with the shared target.
XP presets require 32-bit MinGW with MSVCRT; XP/ReactOS runtime is unverified.

## Validation (2026-12-09)

MSVC 19.52 x64 Debug and Release presets built, installed and staged successfully.
Native smoke tests linked the staged import libraries and loaded the staged DLLs.
KTX1/KTX2 pixel serialization round trips passed in both profiles; the OpenGL
upload entry point is exported. Only system/Visual C++ runtime DLLs are required.
Debug DLL/PDB GUID and age match; a recorded permanent source path resolves.
Import libraries name the normalized DLL. Concurrent source preparation and repeat
reuse were checked. GPU and GPU OpenGL consumers rebuilt in Release x64 using
`_port.txt`. Other architectures and XP/ReactOS runtime remain unverified.
