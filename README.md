# Greyboxer for Godot 4 🏗️

> **Fast, in-engine 3D greyboxing, blockout, and level design toolkit for Godot 4.**  
> Inspired by **ProBuilder** (Unity) and **Unibuilder** (Godot).

Built natively in pure GDScript for **Godot 4.x** (compatible with Forward+, Mobile, and Compatibility renderers). No C#, .NET, or external C++ dependencies required.

---

## 🌟 Key Features

### 1. 📐 Procedural Primitives & Architectural Shapes
- **Box / Cube**: Configurable dimensions, subdivisions, and pivot options (bottom-center or geometric center).
- **Stairs**: Fully customizable width, height, depth, and step count. Includes tread and riser geometry with solid, stepped, or ramp undersides.
- **Ramp / Wedge**: Sloped traversal volumes and angled jump pads.
- **Arch / Vault**: Curved arches with adjustable radius, thickness, arc angle, segments, and column height.
- **Cylinder / Pillar**: Smooth or low-poly columns (octagonal, 12-sided, 16-sided, etc.) with top and bottom caps.
- **Pipe / Hollow Cylinder**: Inner and outer walls with rim caps for industrial tunnels, pipes, and circular cover.
- **Prism / Pitched Roof**: Triangular profile roofs and wedge barriers.
- **Plane / Tile**: Scalable ground and wall tiles.
- **Doorway Wall**: Instant wall blockout with cut-out door frame dimensions.

### 2. 🔨 In-Viewport Modeling Operations
- **Extrude (`E`)**: Extrude any face along its normal or custom direction by a precise distance. Instant room, corridor, and ledge creation.
- **Inset (`I`)**: Inset face inwards with customizable thickness to create window frames, recessed doorways, or decorative panels.
- **Bevel / Chamfer (`B`)**: Soften sharp corners and edges.
- **Subdivide**: Split quads or triangles into 4 smaller polygons for detailed localized shaping.
- **Flip Normals (`F`)**: Invert individual face normals or flip the entire mesh with one click to turn exterior boxes into playable interior rooms.
- **Delete Face (`Del` / `Backspace`)**: Remove faces for instant openings, doorways, windows, and open-roof rooms.
- **Weld Vertices**: Automatically merge duplicate/overlapping vertices within a distance threshold.
- **Full Undo/Redo**: Every single action is fully integrated with Godot's `EditorUndoRedoManager` (`Ctrl+Z` / `Cmd+Z`, `Ctrl+Y` / `Cmd+Shift+Z`).

### 3. 🎨 World-Aligned Triplanar Metric Prototype Shaders
- **Seamless 1-Meter Major Grid**: Crisp anti-aliased grid lines rendered directly on geometry using screen-space derivatives (`fwidth`).
- **0.25-Meter Minor Subdivisions**: Instant visual feedback for human metrics (e.g. 2m doors, 1m railings, 0.25m stair steps).
- **World-Aligned Triplanar Mapping**: Moving, extruding, or scaling shapes maintains seamless metric grid alignment across adjacent walls and floors without UV stretching!
- **8 Industry Standard Prototyping Color Swatches**:
  - 🟧 **Orange**: Main blockout & player focus areas
  - ⬛ **Dark Slate**: Exterior walls & perimeter boundaries
  - ⬜ **Light Concrete**: Floors & walkways
  - 🟦 **Teal**: Interactive elements, doors, and traversal paths
  - 🟥 **Danger Red**: Hazards, kill-zones, and obstacles
  - 🟨 **Caution Yellow**: Objectives and jump pads
  - 🟩 **Safe Green**: Player spawns and checkpoints
  - 🔷 **Deep Blue**: Water and special triggers
- 1-click **"Apply to Face"** or **"Apply to Entire Mesh"**.

### 4. ⚡ Live Collision Generation
- Automatically creates and synchronizes a child `StaticBody3D` and `CollisionShape3D`.
- Choose between **Trimesh (Concave)** for exact level geometry collisions, or **Convex** for optimized physics volumes.
- Physics immediately updates whenever geometry is modified!

### 5. 🚀 Baking & Wavefront .OBJ Export
- **1-Click Bake to Static Mesh**: Converts interactive `GreyboxMesh3D` into a lightweight, standard Godot `MeshInstance3D` with collision, completely detaching addon dependencies for production builds.
- **Wavefront .OBJ & .MTL Exporter**: Clean export with vertices, normals, UVs, and material groupings for detailed high-poly modeling in **Blender**, **Maya**, or other 3D software.

---

## 📂 Project Structure

```
addons/greyboxer/
├── plugin.cfg                                 # Plugin configuration
├── greyboxer_plugin.gd                       # Main EditorPlugin entry point
├── icons/                                    # 22 Vector SVG icons for tools & shapes
├── core/
│   ├── greybox_mesh_data.gd                  # Core topological polygon mesh data structure
│   ├── greybox_mesh_3d.gd                    # Interactive 3D Node (MeshInstance3D)
│   ├── shape_generator.gd                   # Procedural generators (Box, Stairs, Arch, etc.)
│   ├── mesh_operations.gd                   # Modeling operations (Extrude, Inset, Bevel, etc.)
│   └── obj_exporter.gd                      # Standard Wavefront .OBJ + .MTL exporter
├── materials/
│   ├── prototype_grid.gdshader              # World-aligned anti-aliased prototype grid shader
│   └── prototype_materials.gd               # Palette manager & color swatches
└── editor/
    ├── greybox_gizmo_plugin.gd              # 3D Viewport wireframe and face highlight gizmos
    ├── greybox_viewport_overlay.gd          # Floating 3D viewport spatial toolbar
    └── greybox_dock.gd                      # Main Editor dock panel (Shapes, Edit, Materials, Collision, Bake)

scenes/
├── demo_greybox_level.tscn                   # Interactive showcase greybox level
└── player.gd                                # Responsive first-person testing controller

tests/
└── test_greyboxer.gd                        # Automated unit test suite (16 tests, 100% pass)
```

---

## 🎮 Quick Start Guide

### 1. Testing the Included Demo Level
Open the project in Godot or run:
```bash
godot
```
Press **F5** (or Run Project). Use **WASD** to move, **Mouse** to look around, **Space** to jump, and **Shift** to sprint. Explore the multi-tiered arena with stairs, arches, ramps, and pillars!

### 2. Using in the Godot Editor
1. Make sure **Greyboxer** is enabled in **Project -> Project Settings -> Plugins**.
2. Look at the right dock (or spatial editor tabs) for the **Greyboxer** dock.
3. In the **Shapes** tab:
   - Select a shape (e.g. *Stairs* or *Arch*).
   - Adjust width, height, depth, or step count.
   - Click **+ Create Greybox Mesh**.
4. In the 3D Viewport:
   - Switch to **Face Mode** using the top toolbar.
   - Click on any face of your mesh to select it.
   - Press **E** (or click **Extrude Face**) to extrude geometry.
   - Press **I** (or click **Inset Face**) to create an inset border.
   - Click a color swatch in the **Materials** tab to assign prototype colors.
5. In the **Bake / Export** tab:
   - Click **Bake to Static MeshInstance3D** for game-ready performance.
   - Click **Export to .OBJ File...** to export to Blender.

---

## ⌨️ Viewport Shortcuts

| Key | Operation |
| --- | --- |
| `Left Click` | Select Face / Element under mouse |
| `E` | Extrude Selected Face |
| `I` | Inset Selected Face |
| `B` | Bevel Selected Face |
| `F` | Flip Normal |
| `Delete` / `Backspace` | Delete Selected Face |
| `Ctrl+Z` / `Cmd+Z` | Undo last operation |
| `Ctrl+Y` / `Cmd+Shift+Z` | Redo last operation |

---

## 🧪 Automated Testing

Run the test suite headlessly at any time:
```bash
godot --headless -s tests/test_greyboxer.gd
```
Outputs:
```
==========================================
 RESULTS: 16 PASSED, 0 FAILED
==========================================
```

---

## 📦 Copying into Other Godot Projects
To use Greyboxer in your own projects:
1. Copy the `addons/greyboxer` folder into your Godot project's `addons/` directory.
2. Enable **Greyboxer** in **Project Settings -> Plugins**.
3. Start greyboxing!
