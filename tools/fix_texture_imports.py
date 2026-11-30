"""Ajusta os .import das texturas para o celular (rodar depois de gerar modelos/texturas):
- tudo comprimido na memória de vídeo (ETC2/ASTC no Android) em vez de "sem perdas";
- mapas de normal marcados como normal map (compressão própria, sem borrar o relevo);
- texturas de personagem/animal limitadas a 1024 px (a 2048 px pesam 4x mais e no celular
  a diferença não aparece).
Uso: python3 tools/fix_texture_imports.py
"""
import glob
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
changed = 0
for path in glob.glob(os.path.join(ROOT, "assets", "**", "*.png.import"), recursive=True):
    rel = os.path.relpath(path, ROOT).replace(os.sep, "/")
    if rel.startswith("assets/icons/") or "/ui/" in rel:
        continue  # ícones de interface ficam sem perdas (nitidez)
    s = open(path, encoding="utf-8").read()
    if 'importer="texture"' not in s:
        continue
    o = s
    s = re.sub(r"^compress/mode=\d+", "compress/mode=2", s, flags=re.M)
    s = re.sub(r"^mipmaps/generate=\w+", "mipmaps/generate=true", s, flags=re.M)
    if rel.endswith("_normal.png.import"):
        s = re.sub(r"^compress/normal_map=\d+", "compress/normal_map=1", s, flags=re.M)
    if rel.startswith("assets/models/"):
        s = re.sub(r"^process/size_limit=\d+", "process/size_limit=1024", s, flags=re.M)
    if s != o:
        open(path, "w", encoding="utf-8").write(s)
        changed += 1
print("fix_texture_imports: %d arquivos ajustados" % changed)
