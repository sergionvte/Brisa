#!/usr/bin/env python3
"""Mete en un .dmg la app de un .zip ya firmado, junto a la carpeta Aplicaciones.
Uso: python3 Tools/dmg.py dist/Brisa-X.Y.Z.zip dist/Brisa.dmg"""
import plistlib, struct, subprocess, sys, tempfile
from pathlib import Path


def window(places: dict[str, tuple[int, int]], size: tuple[int, int], icon: int) -> bytes:
    """El .DS_Store que le dice a Finder cómo abrir la ventana. Se escribe a mano para no tener que abrirla al prepararlo."""
    def record(name: str, code: bytes, kind: bytes, data: bytes) -> bytes:
        return struct.pack('>I', len(name)) + name.encode('utf-16-be') + code + kind + data

    def blob(data: bytes) -> bytes:
        return struct.pack('>I', len(data)) + data

    look = plistlib.dumps(dict(WindowBounds=f'{{{{200, 200}}, {{{size[0]}, {size[1]}}}}}', ShowSidebar=False, ContainerShowSidebar=False,
                               ShowStatusBar=False, ShowToolbar=False, ShowTabView=False, ShowPathbar=False), fmt=plistlib.FMT_BINARY)
    icons = plistlib.dumps(dict(viewOptionsVersion=1, backgroundType=0, backgroundColorRed=1.0, backgroundColorGreen=1.0, backgroundColorBlue=1.0,
                                arrangeBy='none', iconSize=float(icon), textSize=13.0, gridSpacing=100.0, gridOffsetX=0.0, gridOffsetY=0.0,
                                scrollPositionX=0.0, scrollPositionY=0.0, labelOnBottom=True, showIconPreview=True, showItemInfo=False), fmt=plistlib.FMT_BINARY)
    records = [record('.', b'bwsp', b'blob', blob(look)), record('.', b'icvl', b'type', b'icnv'), record('.', b'icvp', b'blob', blob(icons)),
               record('.', b'vSrn', b'long', struct.pack('>I', 1))]
    records += [record(name, b'Iloc', b'blob', blob(struct.pack('>II', *place) + b'\xff' * 6 + b'\0\0')) for name, place in sorted(places.items(), key=lambda x: x[0].lower())]
    leaf = struct.pack('>II', 0, len(records)) + b''.join(records)
    assert len(leaf) <= 0x1000
    # Tres bloques: el índice (2^11 en 0x800), la raíz del árbol (2^5 en 0x20) y la única hoja (2^12 en 0x1000).
    blocks = [0x800 | 11, 0x20 | 5, 0x1000 | 12]
    taken = {5, 11, 12}
    index = struct.pack('>II', len(blocks), 0) + struct.pack('>256I', *blocks, *[0] * (256 - len(blocks)))
    index += struct.pack('>I', 1) + b'\x04DSDB' + struct.pack('>I', 1)
    index += b''.join(struct.pack('>I', 0) if n < 5 or n in taken or n > 30 else struct.pack('>II', 1, 1 << n) for n in range(32))
    file = bytearray(4 + 0x2000)
    for offset, data in [(-4, struct.pack('>I', 1)), (0, b'Bud1' + struct.pack('>III', 0x800, 0x800, 0x800)),
                         (0x20, struct.pack('>5I', 2, 0, len(records), 1, 0x1000)), (0x800, index), (0x1000, leaf)]:
        file[4 + offset:4 + offset + len(data)] = data
    return bytes(file)


def main(source: str, target: str) -> None:
    run = lambda *command: subprocess.run(command, check=True, stdout=subprocess.DEVNULL)
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        # Se crea solo para quien lo prepara, y la raíz del disco heredaría ese permiso.
        root.chmod(0o755)
        run('ditto', '-x', '-k', source, folder)
        run('codesign', '--verify', '--deep', '--strict', str(root / 'Brisa.app'))
        (root / 'Applications').symlink_to('/Applications')
        (root / '.DS_Store').write_bytes(window({'Brisa.app': (150, 160), 'Applications': (390, 160)}, (540, 360), 128))
        run('hdiutil', 'create', '-quiet', '-ov', '-volname', 'Brisa', '-fs', 'HFS+', '-format', 'ULFO', '-srcfolder', folder, target)
    run('codesign', '--force', '--timestamp=none', '--sign', 'Brisa', target)
    run('hdiutil', 'verify', '-quiet', target)


main(*sys.argv[1:])
