"""Try darker red candidates so green/red differ in lightness (for colour-blind users)."""
import math, json, importlib.util, sys, os
GREEN, YEL, ORG = "#2e9e4f", "#f2c230", "#f08a24"
MAT = {"protan": [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
       "deutan": [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]}
def lin(c): c /= 255; return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
def enc(c): c = min(1, max(0, c)); return round(255 * (12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055))
def rgb(h): return [int(h[i:i + 2], 16) for i in (1, 3, 5)]
def sim(h, k):
    l = [lin(c) for c in rgb(h)]
    return "#%02x%02x%02x" % tuple(enc(sum(MAT[k][i][j] * l[j] for j in range(3))) for i in range(3))
def lab(h):
    r, g, b = [lin(c) for c in rgb(h)]
    X = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047; Y = 0.2126 * r + 0.7152 * g + 0.0722 * b; Z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
    f = lambda t: t ** (1 / 3) if t > 216 / 24389 else (24389 / 27 * t + 16) / 116
    return [116 * f(Y) - 16, 500 * (f(X) - f(Y)), 200 * (f(Y) - f(Z))]
def dE(a, b): return round(math.dist(lab(a), lab(b)), 1)
for red in ["#d63a2f", "#b8302a", "#a82a24", "#9e2620", "#8c221d"]:
    print(red, "L*", round(lab(red)[0], 1), "dL*(green)", round(lab(GREEN)[0] - lab(red)[0], 1),
          "dE deutan g-r", dE(sim(GREEN, "deutan"), sim(red, "deutan")), "protan", dE(sim(GREEN, "protan"), sim(red, "protan")),
          "| dL*(orange)", round(lab(ORG)[0] - lab(red)[0], 1), "dE deutan o-r", dE(sim(ORG, "deutan"), sim(red, "deutan")),
          "dE normal g-r", dE(GREEN, red))
