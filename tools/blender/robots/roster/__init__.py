"""
The campaign roster: every robot is one function here, one file per tier, registered with its level and character id.
A redesign is an edit to that function; build.py finds it by id.
"""
ROBOTS = {}  # id: (level, build function)


def robot(level, name):
    def add(fn):
        ROBOTS[name] = (level, fn)
        return fn
    return add


def load():
    import importlib
    import os
    for f in sorted(os.listdir(os.path.dirname(__file__))):
        if f.startswith("t") and f.endswith(".py"):
            importlib.import_module("roster." + f[:-3])
    return ROBOTS
