# Greyboxer (Godot 4 Addon)

In-engine 3D greyboxing, CSG carving, wall-drawing, and blockout modeling plugin for **Godot 4.x**.

## Installation in a New Project

1. Copy `addons/greyboxer/` into `res://addons/greyboxer/` inside your Godot 4 project.
2. Open **Project → Project Settings → Plugins**.
3. Enable **Greyboxer**.

## Quick Reference

- **Spatial Draw / Carve / Wall Tools**:
  - `Shift+B` — **Draw** (`Box`, `Cylinder`, `Arch`, or `Polygon` irregular shape)
  - `Shift+C` — **Carve** (`Box`, `Cylinder`, `Arch`, or `Polygon` irregular cutout via `GreyboxCSG.subtract`)
  - `Shift+W` — **Walls** (click grid points; finish open walls with **`Finish Wall`**, **`Enter`**, **`Space`**, **Double-Click**, or **clicking the last point again**; close a loop by clicking the first point or **`Close`**)
  - **`Snap` selector** (`Free`, `0.1m`, `0.25m`, `0.5m`, `1.0m`) — defaults to `0.25m` minor grid; **hold `Shift`** to temporarily disable snapping.
- **Selection Modes**: `1` Object · `2` Face · `3` Edge · `4` Vertex · `Esc` Clear · `Ctrl/Cmd+A` Select All Faces
- **Modeling**:
  - `P` / `G` or Drag Face Handle — **Push / Pull** (slide faces without adding walls)
  - `X` / `E` or `Shift+Drag` Face Handle — **Extrude** (create new extruded section; connected for multi-face selection)
  - `I` — **Inset** (uniform mitered inner border)
  - `B` — **Bevel** (inward chamfer/rounded bevel on face perimeter or selected edge; supports `Seg: 1–6` in Dock)
  - **Bridge** — connect 2 selected faces (tunnel punch-through or gap span, supports unequal vertex counts)
  - **Detach** — split selected faces into a new `GreyboxMesh3D`
  - `Shift+F` — Flip normal · `[` / `]` — Rotate ±90° Y
- **Materials & Menus**:
  - `Alt+Left-Click` — Sample face material (Eyedropper)
  - `M` — Paint active material onto selected face(s)
  - `Alt+X` — Open cursor Quick Action Menu

See the root [README.md](../../README.md) for full documentation.
