# Greyboxer for Godot 4

> **Fast, in-engine 3D greyboxing, CSG carving, wall-drawing, and blockout modeling toolkit for Godot 4.**
> Inspired by **ProBuilder**, **TrenchBroom**, and **tsitski ProBuilder Tools**.

Built natively in pure GDScript for **Godot 4.x** (compatible with Forward+, Mobile, and Compatibility renderers). No C#, .NET, or external C++ dependencies required.

---

## Live Workflow Demo

![Greyboxer Workflow Demo](docs/media/greyboxer_workflow_demo.gif)

*Open wall chains (`Shift+W`) -> Vaulted Arch & Irregular L-Polygon CSG cutouts (`Shift+C`) -> Uniform Inset, Extrude, and Multi-Segment Bevel.*

---

## Key Features

### 1. Interactive 3D Viewport Tools (`Draw`, `Cut`, `Wall`)
Activate directly from the top spatial toolbar, the **Shapes** dock tab, or hotkeys—even before selecting a `GreyboxMesh3D`:
- **Draw (`Shift+B`)**: Block out geometry directly on any floor or existing face.
- **Carve (`Shift+C`)**: Subtract cutouts directly out of any overlapping `GreyboxMesh3D` meshes via `GreyboxCSG.subtract` (with clean interior jamb faces and full Undo/Redo).
- **Shape Selector (`Box`, `Cylinder`, `Arch`, `Polygon`)**:
  - **Box / Rect**: Click-drag a rectangle, release, move mouse for height/cut depth, click to commit.
  - **Cylinder / Round**: Click center, drag radius, set depth for circular holes or pillars.
  - **Archway**: Drag width & height on a wall face, set depth for vaulted arch openings.
  - **Polygon (Irregular)**: Click arbitrary vertices directly on any face or floor (L-shapes, triangles, diagonal vents, irregular openings). Finish with **`Finish Shape`**, **`Enter`**, **`Space`**, double-click, or clicking the start/last point, then set cut/extrude depth.
- **Draw Walls (`Shift+W`)**: Click grid points to sketch open wall chains or closed rooms (configurable height & thickness in Dock). Finish open walls with **`Finish Wall`**, clicking the **last point** again, **double-click**, or **`Enter`/`Space`**; close a room loop by clicking the **first point** or **`Close`**.
- **Flexible Grid Snap (`0.25m` default / `Free` / `Shift`)**: Switch between `Free (No Snap)`, `0.1m`, `0.25m`, `0.5m`, and `1.0m`, or **hold `Shift`** anytime for unsnapped off-grid precision.

### 2. Polygonal Modeling Operations & Quick Menus
- **Selection Modes (`1` Object, `2` Face, `3` Edge, `4` Vertex)** with hover preselection, `Shift+Click` multi-select, `Ctrl/Cmd+A` select all faces, and `Esc` clear.
- **Push / Pull (`P` / `G` or Drag Face Handle)**: Slide selected face(s) along their normal without adding side walls (resizes blocks cleanly).
- **Extrude (`X` / `E` or `Shift+Drag` Face Handle)**: Pull out a new section with side walls (multi-face selection extrudes as one connected region with no internal walls).
- **Inset (`I`)**: Create a uniform mitered inner border face on any polygon or rectangle.
- **Bevel (`B`)**: Chamfer or smooth-round (`Seg: 1–6`) selected face perimeters **inward** without bulging outside mesh bounds, or chamfer/bevel a selected edge in Edge mode.
- **Bridge**: Connect 2 selected faces—punches clean tunnels through walls (e.g. after Insetting front & back) or spans gaps across faces (supports matching or differing vertex counts).
- **Detach**: Split selected face(s) out into a separate `GreyboxMesh3D` sibling node.
- **Subdivide / Split Edge / Weld / Snap to Grid / Flip Normals (`Shift+F`)**.
- **`Alt+X` Quick Action Menu** (and `Ops` button): Opens a context action menu at your cursor.
- **Full Undo/Redo**: Every modeling, drawing, carving, boolean, bake, and pivot action integrates with `EditorUndoRedoManager`.

### 3. Procedural Primitives & Architectural Shapes
- `Box`, `Stairs`, `Curved / Spiral Stairs`, `Ramp / Wedge`, `Arch / Vault`, `Cylinder / Pillar`, `Pipe / Hollow Cylinder`, `Cone`, `Sphere / Dome`, `Torus / Ring`, `Prism / Roof`, `Plane`, `Doorway Wall`, plus **Wall Chains** and **Irregular Polygon Prisms**.

### 4. Booleans, Arrays, Materials, Physics & Export
- **Boolean & Assembly (`Bake / Export` tab)**: `Subtract / Carve` (cuts secondary `GreyboxMesh3D` nodes out of the primary target), `Union / Fuse`, and `Merge Meshes`.
- **Duplicate / Linear Array (`Modeling` tab)**: Clone the active `GreyboxMesh3D` `Count` times with an `(X, Y, Z)` step offset.
- **World-Aligned Triplanar Metric Grid (`Materials` tab)**: Seamless `1.0m` major white lines and `0.25m` minor sub-lines with 8 color-coded swatches, **`Alt+Left-Click` Eyedropper**, and **`M`** quick-paint.
- **Collision & Triggers (`Physics` tab)**: Auto-generates `StaticBody3D` (Trimesh or Convex) or `Area3D` trigger volumes with full `collision_layer` / `collision_mask` control.
- **1-Click Bake & `.OBJ`/`.MTL` Export**: Bake to a dependency-free `MeshInstance3D` (with owned collision/`Area3D` children) or export `.obj`/`.mtl` with material colors.

---

## Feature Showcase

### Editor UI, Viewport Bars & Triplanar Grid Palette
![Editor UI, Viewport Bars, and Palette](docs/media/01_editor_ui_and_palette.png)

*Context-aware spatial top/bottom toolbars, the `Modeling` / `Materials` / `Physics` / `Baking` dock tabs, and the 8-color world-triplanar grid palette (`1.0m` major / `0.25m` minor lines).*

### Procedural Primitives Library
![Procedural Primitives Library](docs/media/02_primitives_library.png)

*Parametric blockout primitives generated natively in GDScript with automatic world-aligned grid UVs and collision support.*

### Open Wall Chains & Multi-Shape CSG Carving
![Open Wall Chains and Multi-Shape CSG Carving](docs/media/03_walls_and_irregular_carving.png)

*Draw open `Shift+W` wall chains without closing a room, then subtract `Box`, `Arch`, `Cylinder`, and custom `Polygon` prisms cleanly with interior jamb material assignment.*

### Direct Modeling Tools (`Inset`, `Extrude`, `Bevel`, `Bridge`)
![Modeling Operations: Inset, Extrude, Multi-Segment Bevel, and Bridge](docs/media/04_modeling_operations.png)

*Uniform mitered `Inset` + `Extrude`, crisp `Seg: 1` vs smooth `Seg: 4` inward `Bevel`, and `Bridge` tunnel punch-through across opposite faces.*

### Built With Greyboxer — Sector 7 Stealth Compound (CAREFUL - FUNNY - random stuff have been thrown in by me to test the tool)
![Sector 7 Stealth Compound Built with Greyboxer](docs/media/05_sector7_level_showcase.png)

*Multi-module stealth training compound built with Greyboxer geometry, stairs, crawl pipes, volumetric fog, and real-time lighting.*

---

## Project Structure

```text
addons/greyboxer/
├── plugin.cfg                         # Plugin configuration
├── README.md                          # Compact addon quick reference
├── greyboxer_plugin.gd                # Main EditorPlugin (viewport tools, undo/redo, shortcuts)
├── icons/                             # Vector SVG icons for tools & shapes
├── core/
│   ├── greybox_mesh_data.gd           # Polygon mesh data structure & raycasting
│   ├── greybox_mesh_3d.gd             # Interactive 3D node (MeshInstance3D)
│   ├── shape_generator.gd             # Procedural primitive generators
│   ├── mesh_operations.gd             # Extrude, Inset, Bevel, Bridge, Detach, Weld, Snap
│   ├── mesh_csg.gd                    # 3D BSP Subtract/Union, Wall Chains, Polygon/Arch Cutters
│   └── obj_exporter.gd                # Wavefront .OBJ + .MTL exporter
├── materials/
│   ├── prototype_grid.gdshader        # World-aligned triplanar prototype grid shader
│   └── prototype_materials.gd         # 8-color level design palette
└── editor/
    ├── greybox_gizmo_plugin.gd        # 3D viewport gizmos & Shift+Drag handles
    ├── greybox_viewport_overlay.gd    # Compact top spatial bar + bottom status/action bar + Alt+X menu
    └── greybox_dock.gd                # Right dock panel (Shapes, Modeling, Materials, Physics, Bake/Export)
```

---

## Installing in a New Godot 4 Project

### Option 1: Automatic 1-Step CLI Install (`install.sh`)
```bash
./install.sh /path/to/your/godot/project
```
Copies `addons/greyboxer/` into your project and enables it in `project.godot`.

### Option 2: Manual Copy
1. Copy `addons/greyboxer/` into `your-godot-project/addons/greyboxer/`.
2. Open your project in the **Godot 4 Editor**.
3. Go to **Project → Project Settings → Plugins**.
4. Find **Greyboxer** and check **Enable**.

*(See [INSTALLATION.md](INSTALLATION.md) for Git submodule setup, verification steps, and troubleshooting.)*

---

## Viewport Shortcut Reference

| Shortcut | Action |
| --- | --- |
| `1` / `2` / `3` / `4` | Switch mode: Object / Face / Edge / Vertex |
| `Shift+B` | Toggle **Draw** mode (`Box`, `Cylinder`, `Arch`, `Polygon`) |
| `Shift+C` | Toggle **Carve** mode (`Box`, `Cylinder`, `Arch`, `Polygon`) |
| `Shift+W` | Toggle **Draw Walls** mode |
| `Hold Shift` (drawing) | Temporarily bypass grid snap (`Free`) |
| `Enter` / `Space` | Finish open `Walls` or close `Polygon` shape |
| `Backspace` (drawing) | Undo last `Wall` or `Polygon` point |
| `Esc` | Clear selection / cancel current draw / exit draw mode |
| `Drag` Face Handle | **Push / Pull** face along normal |
| `Shift+Drag` Face Handle | **Extrude** face |
| `P` / `G` | Push / Pull selected face(s) by active step |
| `X` / `E` | Extrude selected face(s) by active step |
| `I` | Uniform mitered **Inset** |
| `B` | **Bevel** face perimeter (or selected edge in Edge mode) |
| `Shift+F` | Flip selected face normal(s) |
| `[` / `]` | Rotate ±90° around Y |
| `Alt+Left-Click` | Eyedropper (sample face material) |
| `M` | Paint active material onto selected face(s) |
| `Alt+X` | Open Quick Action Menu at cursor |
| `Ctrl/Cmd+A` | Select all faces |
| `Del` / `Backspace` | Delete selected face(s) |

---

## Automated Testing

Run the headless test suite:
```bash
godot --headless -s tests/test_greyboxer.gd
```
