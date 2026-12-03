"""Blender 4.3.2 -b --factory-startup --disable-autoexec --python-exit-code 1 -P build.py"""
from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
shared = here.parent / 'train-express-cab-01' / 'build.py'
if __name__ == '__main__':
    runpy.run_path(str(shared))['build'](here)
