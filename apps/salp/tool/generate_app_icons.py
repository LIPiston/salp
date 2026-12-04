#!/usr/bin/env python3
"""Render the salp application icon from assets/icons/app_icon.svg."""
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

APP = Path(__file__).resolve().parents[1]
SVG = APP / 'assets/icons/app_icon.svg'

ANDROID_SIZES = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
}
LINUX_SIZES = (16, 32, 48, 64, 128, 256, 512)
WINDOWS_SIZES = (16, 24, 32, 48, 64, 128, 256)


def render(size, output):
    output.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ['rsvg-convert', '-w', str(size), '-h', str(size), '-o', str(output), str(SVG)],
        check=True,
    )


def main():
    for density, size in ANDROID_SIZES.items():
        render(size, APP / 'android/app/src/main/res' / f'mipmap-{density}' / 'ic_launcher.png')

    for size in LINUX_SIZES:
        render(size, APP / 'packaging/linux/icons/hicolor' / f'{size}x{size}/apps/dev.salp.salp.png')

    windows = APP / 'windows/runner/resources/app_icon.ico'
    with tempfile.TemporaryDirectory() as folder:
        master = Path(folder) / 'app_icon_512.png'
        render(512, master)
        with Image.open(master) as image:
            image.convert('RGBA').save(
                windows, format='ICO', sizes=[(size, size) for size in WINDOWS_SIZES])


if __name__ == '__main__':
    main()
