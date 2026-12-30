#!/bin/sh
# compiles floats.rs (needs rustc and VS2019 build tools; floats.exe is kept next to it, so this is only for edits)
cd "$(dirname "$0")"
V="C:/Program Files (x86)/Microsoft Visual Studio/2019/Community/VC/Tools/MSVC/14.29.30133"; K="C:/Program Files (x86)/Windows Kits/10/Lib/10.0.22621.0"
LIB="$V/lib/x64;$K/um/x64;$K/ucrt/x64" rustc --edition 2021 -O -C linker="$V/bin/Hostx64/x64/link.exe" floats.rs -o floats.exe && rm -f floats.pdb
