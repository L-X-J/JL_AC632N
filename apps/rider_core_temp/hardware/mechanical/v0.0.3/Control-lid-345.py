"""Rider v0.0.3 replacement lid for the Hai Meng 345 silicone button, in mm."""
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from build123d import import_step

from RiderCompact import KEY, ROOT, TOP, pin

MOUNT_D = 7.20
MOUNT_THICKNESS = 1.50
LAND_D = 12.00
LAND_Z = TOP + .55
SKIRT_RELIEF_D = 10.60
INNER_FACE_Z = LAND_Z - MOUNT_THICKNESS


def gen_step():
    # Use the released lid to preserve the fit with already printed v0.0.3 shells.
    with TemporaryDirectory() as tmp, ZipFile(ROOT / 'Rider-CoreTemp-v0.0.3-3D.zip') as archive:
        original = 'Rider-CoreTemp-v0.0.3-3D/Parts-STEP/Control-lid.step'
        lid = import_step(archive.extract(original, Path(tmp)))

    land_base = TOP - .65
    lid += pin(*KEY, land_base, LAND_D, LAND_Z - land_base)
    # Give the inner skirt room above the USB-C receptacle and restore the
    # 1.50 mm wall that seats in the cap's groove.
    relief_start = TOP - 2.0
    lid -= pin(*KEY, relief_start, SKIRT_RELIEF_D, INNER_FACE_Z - relief_start)
    lid -= pin(*KEY, relief_start, MOUNT_D, LAND_Z - relief_start + .25)
    lid = lid.clean()
    lid.label = 'Control-lid-345'
    return lid
