import os
import sys

# Avoid leaking host site-packages cv2 into the bundled app
sys.path = [p for p in sys.path if 'cv2' not in p]

# When running from a PyInstaller onefile/onedir bundle, _MEIPASS contains
# the unpacked resources. Add likely cv2 locations.
if hasattr(sys, '_MEIPASS'):
    bundle_dir = sys._MEIPASS
    candidates = [
        os.path.join(bundle_dir, 'cv2'),
        os.path.join(bundle_dir, 'cv2', 'python-3.7'),
        os.path.join(bundle_dir, 'cv2', 'python-3.8'),
    ]
    for p in candidates:
        if os.path.isdir(p) and p not in sys.path:
            sys.path.insert(0, p)
