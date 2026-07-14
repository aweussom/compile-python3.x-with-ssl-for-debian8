#!/usr/bin/env python3
"""
Minimal test application for the modern build template.
Demonstrates Python 3.12 + OpenSSL 3.3 LTS + urllib3 2.x compatibility.
"""

import sys
import ssl
import platform


def main():
    print("=" * 60)
    print("Modern Python Build Template - Test Application")
    print("=" * 60)
    print()

    # Python version
    print(f"Python Version: {sys.version}")
    print(f"Python Executable: {sys.executable}")
    print()

    # OpenSSL version
    print(f"OpenSSL Version: {ssl.OPENSSL_VERSION}")
    print(f"OpenSSL Version Info: {ssl.OPENSSL_VERSION_INFO}")
    print()

    # Platform info
    print(f"Platform: {platform.platform()}")
    print(f"Architecture: {platform.machine()}")
    print(f"glibc Version: {platform.libc_ver()}")
    print()

    # Test urllib3 2.x import (requires OpenSSL 1.1.1+)
    try:
        import urllib3
        print(f"urllib3 Version: {urllib3.__version__}")
        print(f"urllib3 2.x: {'YES' if urllib3.__version__.startswith('2') else 'NO'}")
        print()
    except ImportError:
        print("urllib3: NOT INSTALLED (optional)")
        print()

    # Git version info (if available)
    try:
        from git_info import __version__, __branch__, __commit__
        print(f"Build Version: {__version__}")
        print(f"Git Branch: {__branch__}")
        print(f"Git Commit: {__commit__}")
        print()
    except ImportError:
        print("Build Version: (git_info.py not found)")
        print()

    print("=" * 60)
    print("SUCCESS: Binary is working correctly!")
    print("=" * 60)

    return 0


if __name__ == "__main__":
    sys.exit(main())
