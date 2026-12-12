"""Simple OS – helpers shared by the Python tools (#198). Standard library only.

A tool loads it with
    sys.dont_write_bytecode = True  # no __pycache__ in /usr/local when a root helper imports it (#99)
    sys.path.insert(0, "/usr/local/lib/simpleos/python")
    from simpleos.i18n import _
The path is fixed on purpose: no environment variable decides what a root helper imports.
"""
