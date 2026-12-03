"""Prépare la texture de peau du corps de référence (2048 px) à partir de la peau
CC0 MakeHuman « young_asian_male » (512 px dans la seule copie joignable, voir
LICENCES.md) : agrandissement Lanczos + léger renforcement des détails.
Usage : python3 tools/personnages/peau.py"""
import os
from PIL import Image, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__))
src = Image.open(os.path.join(HERE, "sources", "young_lightskinned_male_diffuse3.png")).convert("RGB")
im = src.resize((2048, 2048), Image.LANCZOS).filter(ImageFilter.UnsharpMask(radius=3, percent=60, threshold=2))
os.makedirs(os.path.join(HERE, "build"), exist_ok=True)
im.save(os.path.join(HERE, "build", "peau_homme.png"), optimize=True)
print("ok", im.size)
