"""Rider CoreTemp, mm. XY origin is PCB centre. Z=0 is the outer skin face."""
from functools import lru_cache
from pathlib import Path
from math import acos, tan

from build123d import (Align, Axis, Box, Color, Compound, Cylinder, Pos, RectangleRounded,
                       Circle, Edge, Plane, Vector, Wire, Rot, sweep, export_step, export_stl, extrude, fillet, loft)

ROOT = Path(__file__).resolve().parent
WIDTH, HEIGHT, CORNER = 39.8, 26.4, 6.0
FLOOR, SEAM, ROOF, TOP = 1.55, 8.75, 10.10, 11.65
PCB_BOTTOM, PCB_THICKNESS = 6.05, 1.584
CLIP_Y, SCREW_X = -1.75, 17.25
PROBE = (-12.35, -6.50)
KEY = (945 * .0254 - 13.5, 663 * .0254 - 11.028)
LENS = (0.99, -7.65)
PRINT_PARTS = ('Skin-shell', 'Control-lid', 'Strap-bridge')
MID_BASE = (Align.CENTER, Align.CENTER, Align.MIN)


def block(x, y, z, w, h, thickness):
    return Pos(x, y, z) * Box(w, h, thickness, align=MID_BASE)


def round_box(x, y, z, w, h, radius, thickness):
    return Pos(x, y, z) * extrude(RectangleRounded(w, h, radius), amount=thickness)


def pin(x, y, z, diameter, height):
    return Pos(x, y, z) * Cylinder(diameter / 2, height, align=MID_BASE)


def soften_face(part, high, radius):
    edges = part.faces().sort_by(Axis.Z)[-1 if high else 0].edges()
    return fillet(edges, radius)


def board_seats(side):
    # The south-east support clears the horizontal ACH lead exit.
    return (-8.2, 4.65) if side < 0 else (-5.4, 12.45)


def shell():
    # The underside narrows towards skin. Offset inner sections keep a continuous wall.
    def section(w, h, r, z):
        return Pos(0, 0, z) * RectangleRounded(w, h, r)
    bevel_height = 3.35
    solid = loft([section(WIDTH-3.6, HEIGHT-3.0, CORNER-.7, 0),
                  section(WIDTH, HEIGHT, CORNER, bevel_height)], ruled=True)
    solid += round_box(0, 0, bevel_height, WIDTH, HEIGHT, CORNER, SEAM-bevel_height)
    solid = soften_face(solid, False, .9)
    solid = soften_face(solid, True, .26)
    exterior = solid
    cavity = loft([section(WIDTH-5.6, HEIGHT-5.3, CORNER-2.2, FLOOR),
                   section(WIDTH-3.2, HEIGHT-3.2, CORNER-1.6, bevel_height+.4)], ruled=True)
    cavity += round_box(0, 0, bevel_height+.4, WIDTH-3.2, HEIGHT-3.2, CORNER-1.6, SEAM)
    solid -= cavity
    # The stepped contact raises the sensing face to the flat FPC bed.
    px, py = PROBE
    solid -= pin(px, py, -1, 8.8, 1.5)
    solid -= pin(px, py, .49, 6.20, 2)
    # Shallow tail recess starts beyond the outside counterbore; the annular land stays intact.
    solid -= round_box(px+15.90,py,1.26,21.5,2.75,.80,1.0)
    solid -= round_box(px+23.70,py,1.26,6.10,5.20,.8,1.0)
    for side in (-1, 1):
        x = side * SCREW_X
        solid += pin(x, CLIP_Y, FLOOR-.05, 5.05, SEAM-FLOOR+.05)
        solid -= pin(x, CLIP_Y, 3.6, 1.65, SEAM)
        # Width locators oppose independent length locators. Short ledges avoid the battery.
        if side < 0:
            solid += block(-14.52, 1, FLOOR-.05, 1.34, 4, PCB_BOTTOM-FLOOR+1.2)
        else:
            solid += block(15.85, 1, FLOOR-.05, 1.30, 4, PCB_BOTTOM-FLOOR+.05)
            solid += block(15.17, 1, 5.55, 2.65, 4, 1.65)
        for x in board_seats(side):
            solid += block(x, side*10.42, 4.96, 3.0, 3.40, PCB_BOTTOM-4.96)
            solid += block(x, side*10.47, PCB_BOTTOM-.05, 3.0, 1.24, 1.45)
    return (solid & exterior).clean()


def lid():
    top = soften_face(round_box(0, 0, SEAM, WIDTH, HEIGHT, CORNER, TOP-SEAM), True, 1.28)
    top -= round_box(0, 0, SEAM-.1, WIDTH-3.2, HEIGHT-3.2, CORNER-1.6, ROOF-SEAM+.1)
    # Male perimeter lip with 0.35 mm lateral assembly allowance per side.
    tongue = round_box(0, 0, 7.85, WIDTH-3.9, HEIGHT-3.9, CORNER-1.95, 1.22)
    tongue -= round_box(0, 0, 7.7, WIDTH-6.3, HEIGHT-6.3, CORNER-3.15, 1.6)
    # Shoulder anchors the tongue to the shell wall, including the top of the overlap.
    rim = round_box(0, 0, SEAM, WIDTH-1.6, HEIGHT-1.6, CORNER-.8, .55)
    rim -= round_box(0, 0, SEAM-.1, WIDTH-6.3, HEIGHT-6.3, CORNER-3.15, .8)
    for side in (-1, 1):
        x = side*SCREW_X
        tongue -= pin(x, CLIP_Y, 7.65, 5.8, 2)
        top += pin(x, CLIP_Y, SEAM, 5.05, ROOF-SEAM+.05)
        for k in board_seats(side):
            # Keep a small axial clearance above the board; stops only touch on shock.
            top += block(k, side*8.90, 8.60, 2.1, 1.24, ROOF-8.60+.08)
    top += rim + tongue
    # Break only the internal tongue at the two board-edge wire turns.
    for x, y, width in [(8.73, -10.52, 4.8), (5.02, 10.42, 8.9)]:
        top -= block(x, y, 7.64, width, 2.20, 1.83)
    for side in (-1, 1):
        top -= pin(side*SCREW_X, CLIP_Y, 7.5, 2.45, 5)
    top -= pin(*KEY, 9.7, 3.55, 3)
    top -= pin(*KEY, 11.16, 7.5, 1.0)
    top += round_box(*LENS, 9.55, 7.9, 5.55, 2.5, .65)
    top -= round_box(*LENS, 9.4, 5.35, 3.08, 1.38, 3)
    top -= round_box(*LENS, 10.77, 6.8, 4.5, 1.95, 1.2)
    return top.clean()


def clip():
    # A closed strap tunnel with radiused edges; service screws retain both ends.
    bridge = soften_face(round_box(0, CLIP_Y, 14.55, 39.45, 7.7, 3.2, 2.15), True, .68)
    bridge = soften_face(bridge, False, .45)
    for side in (-1, 1):
        foot = round_box(side*17.47, CLIP_Y, TOP, 4.4, 7.4, 1.95, 3.55)
        bridge += foot
        bridge -= pin(side*SCREW_X, CLIP_Y, TOP-.1, 2.45, 5.6)
        bridge -= pin(side*SCREW_X, CLIP_Y, 14.82, 4.1, 2.4)
    # Three recessed diagonal tactile marks are visible on the outside of the strap.
    for x in (-4.0, -1.4, 1.2):
        groove = round_box(0, 0, 15.84, 1.0, 3.5, .46, 1.1)
        bridge -= Pos(x, CLIP_Y, 0) * Rot(0, 0, -24) * groove
    return bridge.clean()


def wire_envelope(points, diameter, bend):
    """Sweep a round insulated wire along tangent lines and circular bends (mm)."""
    points = [Vector(p) for p in points]
    edges = []
    start = points[0]
    for a, b, c in zip(points, points[1:], points[2:]):
        into = (b-a).normalized()
        out = (c-b).normalized()
        trim = bend * tan(acos(max(-1.0, min(1.0, into.dot(out)))) / 2)
        first, last = b-into*trim, b+out*trim
        if (first-start).dot(into) <= 0:
            raise ValueError(f"Wire bends overlap near {b}")
        edges.extend((Edge.make_line(start, first), Edge.make_tangent_arc(first, into, last)))
        start = last
    if (points[-1]-start).dot(points[-1]-points[-2]) <= 0:
        raise ValueError("Wire bend exceeds the end segment")
    edges.append(Edge.make_line(start, points[-1]))
    face = Plane(origin=points[0], z_dir=points[1]-points[0]) * Circle(diameter/2)
    return sweep(face, Wire(edges))


def cell_lead(index, lift=0, slack_shift=0):
    """ACH pin 1 is BAT_IN. Unfold the under-board loop to service the plug."""
    x = 8.125 + 1.2*index
    low = 4.14 - .90*index
    end_y = -3.10 + .90*index
    x_turn = -8.70 - .80*index
    park_y = -5.55 - slack_shift
    pts = [(x,-7.65,8.48+lift),(x,-10.50,8.48+lift),(x,-10.50,low),
           (-.8,-10.50,low),(-.8,park_y,low),(-5.45,park_y,low),
           (-5.45,-9.85,low),(x_turn,-9.85,low),(x_turn,end_y,low),
           (-6.65,end_y,low)]
    return wire_envelope(pts,.63,1.10)


def probe_lead(index):
    # Tail faces +X. GND, DQ, VDD appear in that order from +Y to -Y.
    x = 13.88 + .01*index
    y = PROBE[1]+1.5-index*1.5
    top = 10.12 + .05*index
    low = 2.55 + .83*index
    pin_x = 629*.0254-13.5 + 2.54*index
    pin_y = 735*.0254-11.028
    pts = [(11.15,y,2.06),(x,y,2.06),(x,y+2.1,low),(x,top,low),
           (pin_x,top,low),(pin_x,top,8.72),(pin_x,pin_y,8.72),(pin_x,pin_y,7.71)]
    insulation = wire_envelope(pts,.50,.95)
    return insulation + pin(pin_x,pin_y,6.15,.25,1.57)


def named(part, name, rgb):
    part.label = name
    part.color = Color(*rgb)
    return part


@lru_cache
def product():
    parts = dict(zip(PRINT_PARTS, [shell(), lid(), clip()]))
    parts['Contact-disc'] = soften_face(pin(*PROBE, -.30, 8.0, .8), False, .22) + pin(*PROBE,.49,5.50,1.11)
    # Silicone flange is bonded in its counterbore. Trim plunger against the assembled SW1.
    parts['Key-membrane'] = pin(*KEY, 11.21, 7.15, .52) + pin(*KEY, 9.97, 2.35, 1.26)
    lens = round_box(*LENS, 10.82, 6.10, 3.8, 1.70, .86)
    parts['Indicator-lens'] = lens + round_box(*LENS, 9.04, 4.75, 2.48, 1.1, 1.83)
    # Keep the metal battery envelope away from the antenna corner. The cell is taped to the floor.
    parts['Protected-cell-envelope'] = round_box(3.05, 1.90, 1.75, 19.5, 12.4, .9, 3.5)
    # GT-M601 drawing: 28 mm overall; copper contact on the underside, chip on top.
    px, py = PROBE
    head = pin(px, py, 1.66, 5.50, .15) + block(px, py, 1.80, 2.5, 2.7, .66)
    neck = block(px+12,py,1.66,21.0,1.50,.15)
    parts['M601-flex'] = head + neck + block(px+23.45,py,1.66,3.60,4.0,.15)
    # ENVELOPE only in the shell STEP. Detailed placed ECAD geometry ships separately.
    parts['PCB-envelope'] = block(0, 0, PCB_BOTTOM, 27, 18.5, PCB_THICKNESS)
    parts['SW1-envelope'] = block(*KEY, PCB_BOTTOM+PCB_THICKNESS, 2.9, 4.8, 1.95)
    for side in (-1, 1):
        x, y = side*SCREW_X, CLIP_Y
        screw = pin(x, y, 4.82, 1.95, 10.01) + pin(x, y, 14.82, 3.72, 1.28)
        cross = block(x,y,15.53,2.1,.52,.75) + block(x,y,15.53,.52,2.1,.75)
        parts['Screw-'+('L' if side < 0 else 'R')] = screw - cross
    palette = [(0.16,.19,.20),(.23,.28,.28),(.13,.39,.37),(.73,.75,.73),
               (.10,.15,.16),(.57,.81,.79),(.57,.59,.60),(.82,.40,.08),(.04,.29,.2),
               (.23,.23,.24),(.34,.37,.37),(.34,.37,.37)]
    result = {k:named(v,k,c) for (k,v),c in zip(parts.items(),palette,strict=True)}
    plug = block(8.725,-6.00,7.834,2.6,3.8,1.20)
    result['ACHR-mating-envelope'] = named(plug,'ACHR-mating-envelope',(.85,.84,.78))
    for i,(name,color) in enumerate([('Battery-positive',(.72,.12,.09)),('Battery-negative',(.16,.17,.18))]):
        result[name] = named(cell_lead(i),name,color)
    for i,(name,color) in enumerate([('Probe-GND',(.21,.23,.24)),('Probe-DQ',(.16,.51,.76)),('Probe-VDD',(.75,.36,.10))]):
        result[name] = named(probe_lead(i),name,color)
    # Three soft nonconductive pads preload the board against its seats. STEP shows installed height.
    for label, x, y in [('Foam-SW',-8.20,-8.72),('Foam-SE',4.65,-8.72),('Foam-NE',12.45,8.72)]:
        pad = block(x,y,PCB_BOTTOM+PCB_THICKNESS,1.7,.80,8.60-PCB_BOTTOM-PCB_THICKNESS)
        result[label] = named(pad,label,(.32,.33,.34))
    return result


def export_populated_assembly():
    """Store the detailed supplier solids in assembled position for mechanical CAD handoff."""
    from tempfile import TemporaryDirectory
    from zipfile import ZipFile, ZIP_DEFLATED
    from build123d import import_step

    electronics = import_step(ROOT/'Populated-PCBA.step').moved(Pos(0, 0, PCB_BOTTOM))
    electronics.label = 'Populated PCBA'
    fitted = [p for n, p in product().items() if n not in {'PCB-envelope', 'SW1-envelope'}]
    assembly = Compound(children=[*fitted, electronics], label='Rider CoreTemp')
    with TemporaryDirectory() as tmp:
        filename = Path(tmp)/'Rider-populated.step'
        export_step(assembly, filename)
        with ZipFile(ROOT/'Rider-populated-STEP.zip', 'w', ZIP_DEFLATED) as archive:
            archive.write(filename, filename.name)


def gen_step():
    return Compound(children=list(product().values()), label='Rider CoreTemp')


if __name__ == '__main__':
    out = ROOT/'print'
    out.mkdir(exist_ok=True)
    for name in PRINT_PARTS:
        part = product()[name]
        assert part.is_valid and len(part.solids()) == 1, name
        # Individual order meshes rest on Z=0, in millimetres.
        part = part.moved(Pos(0, 0, -part.bounding_box().min.Z))
        export_stl(part, out/(name+'.stl'), tolerance=.025, angular_tolerance=.12)
        export_step(part, out/(name+'.step'))

    # Two guides share a sacrificial carrier, cut only where tabs meet the flange.
    lens = product()['Indicator-lens'].moved(Pos(-LENS[0], -LENS[1], -9.04))
    runner = round_box(0, -4.45, 1.33, 17, 2.0, .8, 1.31)
    for x in (-5, 5):
        runner += block(x, -2.7, 1.78, 1.1, 2.36, .86) + lens.moved(Pos(x, 0, 0))
    runner = runner.clean()
    assert len(runner.solids()) == 1 and runner.is_valid
    export_stl(runner, out/'Clear-lenses.stl', tolerance=.025, angular_tolerance=.12)
    export_step(runner, out/'Clear-lenses.step')
    for name in ('Contact-disc','Key-membrane'):
        part = product()[name]
        export_step(part.moved(Pos(0,0,-part.bounding_box().min.Z)),ROOT/(name+'.step'))
    export_populated_assembly()
