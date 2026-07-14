# -*- mode: python ; coding: utf-8 -*-
"""
Example PyInstaller spec for the modern template (Python 3.12 + OpenSSL 3.3 LTS).
Demonstrates a basic onefile binary with proper path resolution.

Note: written for PyInstaller 6.x — the 5.x-era arguments (block_cipher,
a.zipfiles, win_no_prefer_redirects, ...) were removed in 6.0.
"""

import os

# Get project root from environment or use current directory
# (the build script exports APP_ROOT=/tmp/src inside the container)
project_root = os.path.abspath(os.environ.get('APP_ROOT', os.getcwd()))

a = Analysis(
    [os.path.join(project_root, "hello.py")],
    pathex=[],
    binaries=[],
    datas=[],
    hiddenimports=[],
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=[],
    noarchive=False,
)

pyz = PYZ(a.pure)

exe = EXE(
    pyz,
    a.scripts,
    a.binaries,
    a.datas,
    [],
    name="hello",
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=True,
    upx_exclude=[],
    runtime_tmpdir=None,
    console=True,
)
