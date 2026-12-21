# TeachCanvas (`v1.1.0`)

A lightweight, **zero-latency** native iPadOS teaching canvas and note-taking app built with **SwiftUI**, **Apple `PencilKit`**, and **`PDFKit`** — with no background spellcheck, no handwriting indexing, and no AI bloat.

## Key Features
- **Zero-latency Apple Pencil ink** via Apple's native 120Hz `PKCanvasView` with palm rejection (`Apple Pencil Only` toggle)
- **iCloud Drive / Files Folder Storage (`v1.1.0`):** Link a real folder in **iCloud Drive** (e.g., `iCloud Drive › TeachCanvas Notes`) so your notes stay safe across app updates and sync between your iPads for free
- **Dockable Tool Panel:** Docked at the **Top** by default (Goodnotes-style), movable to **Bottom, Left, Right, or Apple Floating** anytime
- **Folders & Subfolders:** Unlimited nested folders → notebooks → multi-page canvases
- **Paper Templates & Sizes:** Blank, Lined, Grid, Dotted, and Dark Chalkboard; Slide (4:3), Portrait (A4), or Large Board
- **Import PDFs & Images:** Import multi-page PDF slides/worksheets as notebooks or append pages; insert & resize images from Photos or Files
- **Presentation Mode + Laser Pointer:** Distraction-free full-screen teaching mode with a glowing red fading laser pointer and optional live pen toggle
- **Share & Lasso-Snap:** Share full notebooks as PDF, pages as PNG/PDF, or circle any region with **Lasso & Share** to send directly via **WhatsApp** or **AirDrop**
- **1-Tap Backup Export/Import:** Export/import portable `.teachcanvas.json` notebooks anytime

## How to Run on Your iPad (No Xcode Needed)
1. Install Apple's free **Swift Playgrounds** app from the iPad App Store.
2. Download `TeachCanvas-v1.1.0.swiftpm.zip` from Google Drive onto your iPad in the **Files** app and tap it to unzip `TeachCanvas.swiftpm`.
3. Tap **`TeachCanvas.swiftpm`** to open it in **Swift Playgrounds**, then tap **Run** (`▶`).
4. **First-time setup (recommended):** Tap **"Link iCloud Drive Folder"** at the top of the sidebar and pick (or create) `iCloud Drive › TeachCanvas Notes`. All your notes will live safely there across future app updates and sync to your other iPad.
