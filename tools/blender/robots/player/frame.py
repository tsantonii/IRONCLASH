"""What is inside every robot, whatever it wears; and the housing that wiring hangs on in pictures."""
from . import part
from .lib import *
import parts


@part("Frame", "Bastion")
def frame(r):
    r.joint("Torso")
    r.bellows("rub", .46, -.06, .34, 3, .82)
    r.loft("dk", [(.26, 1.02, .76), (.7, 1.24, .82), (1.5, 1.4, .8), (1.8, 1.0, .62)], corner=.4, n=2, bevel=.03)
    for z in (.5, .74, .98, 1.22, 1.46):  # the spine
        r.box("st", (.26, .12, .15), (0, .46, z), bevel=.025)
    r.piston((.46, .28, .0), (.56, .32, .72), .06, body="st", shaft="cr", mir=True)
    r.cyl("dk", .37, .2, (0, 0, 1.82), n=14, bevel=.03, r2=.33)
    r.ring("st", .35, .05, (0, 0, 1.92), n=14, m=5)
    r.piston((.5, .1, 1.66), (.2, .08, 1.98), .05, body="dk", shaft="cr", mir=True)
    r.cyl("st", .17, .62, (.98, 0, 1.65), (0, 90, 0), n=12, bevel=.02, mir=True)  # shoulder axle
    r.cyl("dk", .25, .12, (1.17, 0, 1.65), (0, 90, 0), n=12, bevel=.025, mir=True)
    r.joint("Head")
    r.bellows("rub", .23, -.08, .14, 2, 1)
    r.joint("Hips")
    r.loft("dk", [(-.34, .46, .46), (-.1, .98, .7), (.18, 1.1, .76), (.32, .96, .66)], corner=.45, n=2, bevel=.035)
    r.cyl("st", .15, .3, (.58, 0, -.24), (0, 90, 0), n=10, bevel=.02, mir=True)
    r.joint("UpperArm")
    r.ball("dk", .34, (0, 0, 0), u=12, v=7)
    r.cyl("st", .2, .1, (-.3, 0, 0), (0, 90, 0), n=12, bevel=.02)
    r.loft("dk", [(-.9, .34, .36), (-.5, .42, .44), (-.18, .38, .4)], corner=.6, n=2, bevel=.02)
    r.piston((-.05, .25, -.28), (-.03, .22, -.9), .05, body="st", shaft="cr")
    r.cyl("dk", .19, .46, (0, 0, -.95), (0, 90, 0), n=12, bevel=.02)
    r.joint("Forearm")
    r.loft("dk", [(-.84, .38, .4), (-.5, .42, .44), (-.02, .26, .28)], corner=.5, n=2, bevel=.02)
    r.cyl("st", .25, .07, (.02, 0, -.8), n=12, bevel=.015)
    r.cyl("rub", .2, .12, (.02, 0, -.86), n=10, bevel=0)
    fist(r)
    r.joint("Thigh")
    r.ball("dk", .3, (0, 0, 0), u=12, v=7)
    r.loft("dk", [(-1.0, .36, .42), (-.6, .44, .5), (-.12, .46, .5)], corner=.5, n=2, bevel=.025)
    r.piston((-.04, .3, -.2), (-.02, .25, -1.0), .06, body="st", shaft="cr")
    r.cyl("dk", .2, .52, (0, 0, -1.1), (0, 90, 0), n=12, bevel=.025)
    r.joint("Shin")
    r.loft("dk", [(-1.02, .38, .44), (-.5, .42, .5), (-.05, .32, .36)], corner=.5, n=2, bevel=.02)
    r.piston((0, .3, -.2), (0, .28, -.96), .055, body="st", shaft="cr")
    r.cyl("st", .14, .5, (0, .04, -1.0), (0, 90, 0), n=10, bevel=.015)


def fist(r, s=1.1, z=-1.02):
    """The frame's hand, closed; hits with its knuckles."""
    r.box("dk", (.5 * s, .6 * s, .32 * s), (.02, 0, z), bevel=.05)
    r.box("st", (.3 * s, .44 * s, .05), (.29 * s, 0, z + .01), (0, 90, 0), bevel=.02)
    for i in range(4):
        y = (-.225 + .15 * i) * s
        q = (.015, 0, .01, .03)[i]
        r.box("dk", (.5 * s, .138 * s, .2 * s), (.02, y, z - .23 * s + q), bevel=.035)
        r.box("st", (.2 * s, .1 * s, .05), (.1, y, z - .335 * s + q), bevel=.012)
    r.box("dk", (.36 * s, .15 * s, .17 * s), (-.08, -.36 * s, z - .05), (0, 18, 0), bevel=.035)


@part("WiringStand", "Mk1", b=(52, 50, 52), p=(66, 62, 62), f="Scratched")
def stand(r):
    r.joint("Torso")
    r.loft("b", [(.34, 1.36, .96), (.44, 1.6, 1.08), (1.5, 1.72, 1.1), (1.66, 1.5, .92)], corner=.18, n=2, bevel=.04)
    for z in (.44, 1.52):
        r.box("p", (.3, .3, .2), (.74, -.46, z), bevel=.04, mir=True)
        r.box("p", (.3, .3, .2), (.74, .46, z), bevel=.04, mir=True)
    r.poly("p", [(-.5, .16), (.5, .16), (.36, -.12), (-.36, -.12)], .08, (0, -.56, 1.42), bevel=.02)
    slot_line(r, .5, .05, (0, -.61, 1.42))
    r.box("p", (.05, .5, .6), (.86, 0, 1.0), bevel=.02, mir=True)
    bolts(r, [(.72, .5), (.72, 1.5)], -.62)
