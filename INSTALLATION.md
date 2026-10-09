# Greyboxer Installation Guide 🚀

This guide explains how to install and activate **Greyboxer** in your Godot 4 project in under 60 seconds.

---

## ⚡ Option 1: Automatic 1-Step CLI Install (Fastest)

If you have cloned this repository, you can use the bundled `install.sh` script to copy and automatically enable Greyboxer in your project with a single command:

```bash
# From the greyboxer repository directory:
./install.sh /path/to/your/godot/project
```

**Example:**
```bash
./install.sh ~/Projects/MyGame
```

This script:
1. Copies `addons/greyboxer/` directly into your project's `addons/` folder.
2. Automatically registers and enables Greyboxer in your `project.godot` file.

---

## 📁 Option 2: Manual Copy (Drag & Drop or Terminal)

### Step 1: Copy the Addon Folder
Copy the `addons/greyboxer` directory into your Godot project's `addons/` directory.

- **Via Terminal:**
  ```bash
  # Create the addons directory if it doesn't exist yet
  mkdir -p /path/to/your/project/addons

  # Copy the greyboxer addon
  cp -R /path/to/greyboxer/addons/greyboxer /path/to/your/project/addons/
  ```

- **Via Finder / File Explorer:**
  1. Open your Godot project folder.
  2. Create an `addons` folder if one does not already exist.
  3. Drag and drop the `greyboxer` folder from `addons/greyboxer` into your project's `addons/` folder.

Your project file tree should look like:
```text
my_godot_project/
├── project.godot
└── addons/
    └── greyboxer/
        ├── plugin.cfg
        ├── greyboxer_plugin.gd
        ├── core/
        ├── editor/
        ├── icons/
        └── materials/
```

---

## 🔗 Option 3: Git Submodule (For Git Repositories)

If your game project is tracked with Git and you want to track upstream updates:

```bash
cd /path/to/your/project
git submodule add https://github.com/michaloleszczuk/greyboxer.git addons/greyboxer
```

---

## 🔌 Activating the Plugin in Godot

Once copied, enable the plugin inside the Godot Editor:

1. Open your project in the **Godot 4 Editor**.
2. In the top-left menu bar, click:  
   **Project** ➔ **Project Settings...**
3. In the Project Settings dialog, select the **Plugins** tab at the top.
4. You will see **Greyboxer** listed with description *"In-engine 3D greyboxing and blockout modeling tool for Godot 4..."*.
5. Check the **Enable** checkbox on the right side.
6. Click **Close**.

---

## ✅ Verifying Installation

To confirm Greyboxer is active:

1. **Check the Right Dock**: Look at the right dock panels (next to Inspector / Node) — you will see the **Greyboxer** tab.
2. **Create a Shape**:
   - Open any 3D scene (e.g. `Main.tscn`).
   - In the **Greyboxer** dock under the **Shapes** tab, select **Stairs** or **Box**.
   - Click **+ Create Greybox Mesh**.
3. **Inspect the Viewport Toolbars**:
   - Select the newly created `GreyboxMesh3D` in the Scene Tree or 3D Viewport.
   - A compact modeling toolbar appears at the top of the 3D Viewport (`GB | Draw | Cut | Wall | [Modes] | Ops | [Mat] | M | Pick`) and a contextual bar appears at the bottom (`Shape | Snap | Step | Push | Ext | Ins | Bev | Bridge | Chamfer | Flip | Del | ... | Status`).
4. **Try Extruding or Carving**:
   - Click on any face of your box and press **E** (or **Shift+Drag** the face handle) to extrude, or **P** to Push/Pull.
   - Press **Shift+C** (`Cut`), pick a shape (`Box`, `Cylinder`, `Arch`, or `Polygon`), and drag/click on a wall face to carve an opening right through it!

---

## 🛠️ Troubleshooting

- **"Could not find type GreyboxMesh3D"**:
  Ensure the plugin is enabled in **Project Settings -> Plugins**. In Godot 4, after enabling a plugin with `@tool` classes, you can press **Project -> Reload Current Project** to refresh class registration.
- **Renderer Compatibility**:
  Greyboxer is compatible with **Forward+**, **Mobile**, and **Compatibility** renderers. The procedural grid shader works across all rendering backends.
