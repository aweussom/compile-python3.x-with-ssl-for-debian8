# -*- mode: python ; coding: utf-8 -*-

block_cipher = None

import os
import glob
import subprocess

try:
    import cv2  # optional; spec remains valid without OpenCV
except Exception:
    cv2 = None

try:
    import imageio
except Exception:
    imageio = None

try:
    from PIL import Image
except Exception:
    Image = None

# Hidden imports commonly required by scientific/Flask stacks.
# Trim this list to what your app actually uses.
hiddenimports = [
    'numpy',
    'imageio',
    'PIL._imaging',
    'PIL._imagingtk',
    'PIL._imagingft',
    'PIL._imagingmath',
    'PIL._imagingmorph',
    'PIL._webp',
    'PIL.Image',
    'PIL.ImageDraw',
    'PIL.GifImagePlugin',
    'imageio.plugins.pillow',
    'PIL.ImageFont',
    'flask',
    'flask.cli',
    'jinja2',
    'werkzeug',
    'markupsafe',
] if (imageio and Image) else []


def get_cv2_ext_path():
    if cv2 is None:
        return None
    cv2_dir = os.path.dirname(cv2.__file__)
    cands = []
    for pat in ('cv2*.so', '*.so'):
        cands.extend(glob.glob(os.path.join(cv2_dir, pat)))
    for path in cands:
        base = os.path.basename(path)
        if base.startswith('cv2') and base.endswith('.so'):
            return path
    return cands[0] if cands else None


def get_opencv_libs():
    cv2_so = get_cv2_ext_path()
    if not cv2_so:
        return []
    try:
        result = subprocess.check_output(['ldd', cv2_so]).decode()
    except Exception:
        return []
    libs = []
    for line in result.split('\n'):
        if '=>' in line:
            parts = line.split('=>', 1)[1].strip().split()
            if not parts:
                continue
            lib_path = parts[0]
            if os.path.isabs(lib_path) and os.path.exists(lib_path):
                if 'libopencv' in os.path.basename(lib_path):
                    libs.append((os.path.basename(lib_path), lib_path, 'BINARY'))
    return libs


extra_datas = []

# Collect Pillow and ImageIO plugin data (when installed)
if Image is not None:
    pillow_path = os.path.dirname(Image.__file__)
    for root, dirs, files in os.walk(pillow_path):
        for file in files:
            full_path = os.path.join(root, file)
            rel_path = os.path.relpath(full_path, pillow_path)
            extra_datas.append((os.path.join('PIL', rel_path), full_path, 'DATA'))

if imageio is not None:
    imageio_plugins_path = os.path.join(os.path.dirname(imageio.__file__), 'plugins')
    if os.path.isdir(imageio_plugins_path):
        for root, dirs, files in os.walk(imageio_plugins_path):
            for file in files:
                full_path = os.path.join(root, file)
                rel_path = os.path.relpath(full_path, imageio_plugins_path)
                extra_datas.append((os.path.join('imageio', 'plugins', rel_path), full_path, 'DATA'))

# Bundle templates/ and static/ if present (Flask/Jinja2 apps)
for top in ('templates', 'static'):
    if os.path.isdir(top):
        for root, dirs, files in os.walk(top):
            for file in files:
                full_path = os.path.join(root, file)
                rel_path = os.path.relpath(full_path, top)
                extra_datas.append((os.path.join(top, rel_path), full_path, 'DATA'))


# Resolve paths relative to this spec file. PyInstaller does not define
# __file__ inside specs; it injects the SPECPATH global (dir of the spec).
this_dir = globals().get('SPECPATH') or os.path.join(os.getcwd(), 'pyinstaller')
repo_root = os.path.abspath(os.path.join(this_dir, os.pardir))
cv2_hook = os.path.join(this_dir, 'cv2_runtime_hook.py')
runtime_hooks = [cv2_hook] if os.path.isfile(cv2_hook) else []


a = Analysis([os.path.join(repo_root, 'hello.py')],
             pathex=[],
             binaries=[],
             datas=[],
             hiddenimports=hiddenimports,
             hookspath=[],
             runtime_hooks=runtime_hooks,
             excludes=[],
             win_no_prefer_redirects=False,
             win_private_assemblies=False,
             cipher=block_cipher,
             noarchive=False)

# Add OpenCV-linked libs detected via ldd
a.binaries += get_opencv_libs()

# Append extra datas collected above (dest, src, 'DATA')
a.datas += extra_datas

pyz = PYZ(a.pure, a.zipped_data, cipher=block_cipher)

exe = EXE(pyz,
          a.scripts,
          a.binaries,
          a.zipfiles,
          a.datas,
          [],
          name='hello',
          debug=False,
          bootloader_ignore_signals=False,
          strip=False,
          upx=True,
          upx_exclude=[],
          runtime_tmpdir=None,
          console=True)
