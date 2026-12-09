"""Rider v0.0.3. Dimensions in mm. The Type-C opening is on the +Y wall."""
from functools import lru_cache
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED

from build123d import (Color, Compound, Edge, Face, Plane, Pos, RectangleRounded,
                       Rot, Wire, export_stl, extrude, import_step, loft)

ROOT = Path(__file__).resolve().parent
spec = spec_from_file_location("rider_mechanics", ROOT.parent / "Rider.py")
legacy = module_from_spec(spec)
spec.loader.exec_module(legacy)
block, pin, round_box = legacy.block, legacy.pin, legacy.round_box
W, H, R = legacy.WIDTH, legacy.HEIGHT, legacy.CORNER
FLOOR, SEAM, ROOF, TOP = 1.55, 6.85, 8.85, 10.35
PCB_Z, PCB_T = 3.45, 1.584
PCB_W, PCB_H = 857 * .0254, (688-173) * .0254
CX, CY = -7.65, .3436
# The long axes of the protected cell and board run parallel in separate bays.
CELL_X, CELL_Y = 8.0, .05
CELL_W, CELL_L, CELL_T = 12.4, 19.5, 3.5
TRAY_W, TRAY_L, TRAY_Z, TRAY_T = 13.15, 20.25, 2.85, .95
CELL_Z = TRAY_Z + TRAY_T + .20
SOUTH, NORTH = CY-PCB_W/2, CY+PCB_W/2
# Transform from the EasyEDA STEP origin to the chest-strap coordinate system.
BOARD_LOCATION = Pos(CX + 430.5*.0254, CY - 428.5*.0254, PCB_Z) * Rot(0,0,90)
KEY = (CX - (612-430.5)*.0254, CY + (482-428.5)*.0254)
USB_X = CX - (434-430.5)*.0254
USB_Z = PCB_Z + PCB_T + 1.63
# The skin contact sits under the logic end of the board, clear of the antenna and J1.
CONTACT = (-12.85, .65)
COPPER_D, COPPER_T, HEAD_TOTAL_T = 5.50, .82, 1.72
SKIN_PROJECTION = .30
SEAT_Z = COPPER_T - SKIN_PROJECTION
POCKET_D, PASSAGE_D = 5.80, 4.60
FLEX_W, FLEX_T = 1.50, .15
RAMP_START, RAMP_END, TAIL_Z = 3.1, 11.1, 1.66
SCREWS = [(s*legacy.SCREW_X, legacy.CLIP_Y - 2.8) for s in (-1,1)]
# Four ledges on the two ends transfer insertion force to the shell.
SEATS = [(CX-5.73, 1), (CX+5.73, 1),
         (CX-(270-430.5)*.0254, -1), (CX-(532-430.5)*.0254, -1)]


def port_gauge(width, height, start_y, depth, radius):
    face = Pos(USB_X,start_y,USB_Z) * (Plane.XZ * RectangleRounded(width,height,radius))
    return extrude(face, amount=depth, dir=(0,1,0))


def port():
    return port_gauge(10.1, 4.4, 8.0, 8.0, .75) + port_gauge(14.0, 7.0, 12.12, 4.0, 1.25)


def flex_ramp(width, bottom_levels, top_levels):
    """Side profile of the flex or its relief, tangent to both horizontal ends."""
    x, y = CONTACT
    start, end = x + RAMP_START, x + RAMP_END
    span = (end - start) / 3
    near_y = y - width / 2
    def points(levels):
        lo, hi = levels
        return [(start, near_y, lo), (start + span, near_y, lo),
                (end - span, near_y, hi), (end, near_y, hi)]
    bottom, top = points(bottom_levels), points(top_levels)
    boundary = Wire([Edge.make_bezier(*bottom), Edge.make_line(bottom[-1], top[-1]),
                     Edge.make_bezier(*reversed(top)), Edge.make_line(top[0], bottom[0])])
    return extrude(Face(boundary), amount=width, dir=(0, 1, 0))


def sensor_relief():
    x, y = CONTACT
    # Insert the bare flex tail first from the skin side. The copper back rests
    # on the annular shoulder; one radial notch clears the flex at its root.
    pocket = pin(x, y, -1, POCKET_D, 1 + SEAT_Z)
    passage = pin(x, y, -1, PASSAGE_D, SEAM + 1)
    width, low_z, high_z = 2.60, SEAT_Z - .06, 1.26
    entry = block(x + RAMP_START / 2, y, low_z, RAMP_START, width, SEAM - low_z)
    ramp = flex_ramp(width, (low_z, high_z), (SEAM, SEAM))
    return pocket + passage + entry + ramp


def m601_parts():
    x, y = CONTACT
    copper = pin(x, y, -SKIN_PROJECTION, COPPER_D, COPPER_T)
    head = pin(x, y, SEAT_Z, 3.20, FLEX_T)
    chip = block(x, y, SEAT_Z + FLEX_T, 2.50, 2.70, HEAD_TOTAL_T - COPPER_T - FLEX_T)
    root = block(x + RAMP_START / 2, y, SEAT_Z, RAMP_START, FLEX_W, FLEX_T)
    ramp = flex_ramp(FLEX_W, (SEAT_Z, TAIL_Z), (SEAT_Z + FLEX_T, TAIL_Z + FLEX_T))
    # Preserve the 28 mm developed length from the copper rim to the tail end.
    dx = RAMP_END - RAMP_START
    bend = Edge.make_bezier((0,0,SEAT_Z), (dx/3,0,SEAT_Z),
                            (2*dx/3,0,TAIL_Z), (dx,0,TAIL_Z))
    end = 28.0 - COPPER_D / 2 - (bend.length - dx)
    tail_length = 3.60
    neck_length = end - tail_length - RAMP_END
    neck = block(x + RAMP_END + neck_length/2, y, TAIL_Z, neck_length, FLEX_W, FLEX_T)
    tail = block(x + end - tail_length/2, y, TAIL_Z, tail_length, 4.00, FLEX_T)
    return copper, head + chip + root + ramp + neck + tail


def skin_shell():
    def section(z,w,h,r):
        return Pos(0,0,z) * RectangleRounded(w,h,r)
    outer = loft([section(0,W-3.6,H-3,R-.7),section(3.35,W,H,R)],ruled=True)
    outer += round_box(0,0,3.35,W,H,R,SEAM-3.35)
    outer = legacy.soften_face(outer,False,.90)
    cavity = loft([section(FLOOR,W-5.6,H-5.3,R-2.2),section(3.75,W-3.2,H-3.2,R-1.6)],ruled=True)
    cavity += round_box(0,0,3.75,W-3.2,H-3.2,R-1.6,SEAM)
    body = outer - cavity
    px,py = CONTACT
    body -= round_box(px+15.9,py,1.26,21.5,2.75,.8,1.0)
    body -= round_box(px+23.7,py,1.26,6.1,5.20,.8,1.0)
    for x,y in SCREWS:
        body += pin(x,y,FLOOR-.05,5.05,SEAM-FLOOR+.05)
        body -= pin(x,y,2.65,1.65,SEAM)
    # Two lands support the removable tray. The M601 tail and its wires pass
    # between the lands before the tray and cell are installed.
    for y,length in [(-6.55,6.30), (7.25,4.70)]:
        body += round_box(CELL_X,y,FLOOR-.05,12.65,length,.45,TRAY_Z-FLOOR+.05)
    for sign in (-1, 1):
        y = CELL_Y + sign*(TRAY_L/2+.26+.66)
        body += block(CELL_X,y,FLOOR-.05,4.8,1.32,TRAY_Z+TRAY_T-FLOOR+.05)
        x = CELL_X + sign*(TRAY_W/2+.26+.40)
        body += block(x,6.85,FLOOR-.05,.8,3.60,TRAY_Z+TRAY_T-FLOOR+.05)
    for x,side in SEATS:
        edge = NORTH if side>0 else SOUTH
        inner, wall = edge-side*.77, side*(H/2-.4)
        body += block(x,(inner+wall)/2,PCB_Z-1.8,1.45,abs(wall-inner),1.8)
        stop = edge + side*.22
        body += block(x,(stop+wall)/2,PCB_Z-.05,1.45,abs(wall-stop),1.25)
        # Side cheeks locate the board in X without bearing on solder joints.
        if side > 0:
            sign = 1 if x>CX else -1
            cheek_x = CX + sign*(PCB_H/2+.22+.34)
            body += block(cheek_x,(inner+wall)/2,PCB_Z-.28,.68,abs(wall-inner),1.45)
    body -= sensor_relief()
    return ((body & outer)-port()).clean()


def control_lid():
    body = legacy.soften_face(round_box(0,0,SEAM,W,H,R,TOP-SEAM),True,1.28)
    body -= round_box(0,0,SEAM-.1,W-3.2,H-3.2,R-1.6,ROOF-SEAM+.1)
    rim = round_box(0,0,SEAM,W-1.6,H-1.6,R-.8,.55)
    rim -= round_box(0,0,SEAM-.1,W-6.3,H-6.3,R-3.15,.8)
    lip = round_box(0,0,SEAM-.90,W-3.9,H-3.9,R-1.95,1.22)
    lip -= round_box(0,0,SEAM-1,W-6.3,H-6.3,R-3.15,1.6)
    # The returning lip ends beside the north PCB corners and receptacle.
    lip -= block(CX,NORTH+1,SEAM-1.1,PCB_H+1.0,4.0,1.6)
    for x,y in SCREWS:
        lip -= pin(x,y,SEAM-1.1,5.8,2.0)
        body += pin(x,y,SEAM,5.05,ROOF-SEAM+.05)
    body += rim+lip
    for x,side in SEATS:
        y = (NORTH if side>0 else SOUTH)-side*.38
        bottom = PCB_Z+PCB_T+.38
        body += block(x,y,bottom,1.15,.60,ROOF-bottom+.08)
    for x,y in SCREWS:
        body -= pin(x,y,SEAM-1.2,2.45,TOP-SEAM+2)
    body -= pin(*KEY,ROOF-.2,3.55,TOP-ROOF+.5)
    body -= pin(*KEY,TOP-.49,7.50,.7)
    return (body-port()).clean()


@lru_cache
def pieces():
    skin,cover = skin_shell(),control_lid()
    clip = legacy.clip().moved(Pos(0,-2.8,TOP-legacy.TOP))
    tray = round_box(CELL_X,CELL_Y,TRAY_Z,TRAY_W,TRAY_L,.9,TRAY_T)
    return {'Skin-shell':skin,'Control-lid':cover,'Strap-bridge':clip,'Battery-tray':tray}


def key_membrane():
    flange_z = TOP-.44
    stem_z = PCB_Z+3.534+.32
    return pin(*KEY,flange_z,7.15,.52) + pin(*KEY,stem_z,2.35,flange_z-stem_z+.06)


@lru_cache
def electronics():
    with TemporaryDirectory() as tmp, ZipFile(ROOT/'Compact-PCBA.step.zip') as z:
        return import_step(z.extract('Compact-PCBA.step', tmp))


def gen_step():
    parts = dict(pieces())
    parts['Key-membrane'] = key_membrane()
    parts['M601-copper'], parts['M601-flex'] = m601_parts()
    parts['Battery-envelope'] = round_box(CELL_X,CELL_Y,CELL_Z,CELL_W,CELL_L,.9,CELL_T)
    cols=[(.16,.19,.20),(.23,.28,.28),(.13,.39,.37),(.37,.41,.43),(.10,.15,.16),
          (.83,.48,.22),(.62,.31,.09),(.62,.66,.70)]
    for (n,s),c in zip(parts.items(),cols,strict=True):
        s.label=n
        s.color=Color(*c)
    pcba = electronics().moved(BOARD_LOCATION)
    pcba.label = 'Populated-PCBA'
    return Compound(children=[*parts.values(),pcba],label='Rider Compact v0.0.3')


if __name__ == '__main__':
    with TemporaryDirectory(dir=ROOT) as tmp:
        archive = Path(tmp) / 'Rider-v0.0.3-print.zip'
        with ZipFile(archive, 'w', ZIP_DEFLATED) as bundle:
            for name, part in pieces().items():
                assert part.is_valid and len(part.solids()) == 1, name
                out = Path(tmp) / (name + '.stl')
                export_stl(part.moved(Pos(0, 0, -part.bounding_box().min.Z)), out, tolerance=.025)
                bundle.write(out, out.name)
        archive.replace(ROOT / archive.name)
