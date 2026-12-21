# TeachCanvas (`v1.3.0`)

A lightweight, **zero-latency** native iPadOS teaching canvas and note-taking app built with **SwiftUI**, **Apple `PencilKit`**, and **`PDFKit`** — with no background spellcheck, no handwriting indexing, and no AI bloat.

## Key Features
- **Goodnotes-Style Library & Multi-Notebook Tabs (`v1.3.0`):**
  - Full-screen Folder/Subfolder grid with **`< Back`** button and clickable breadcrumbs
  - Keep **multiple notebooks open in top tabs** and switch in 1 tap
  - Collapsible **Pages-only** sidebar inside each notebook
- **Zero-Latency Apple Pencil Ink & Goodnotes Top Tool Panel:**
  - **Ball Pen, Fountain Pen, Brush Pen**, and **Highlighter**
  - **12 Direct Customizable Color Slots** + **3 Customizable Size Dots** (with **Solid / Dashed / Dotted** stroke styles)
  - **Stroke Eraser** & **Precision Eraser**
  - **Draw-and-Hold** in regular Pen & Highlighter (~0.45s hold snaps straight lines, circles/ovals, triangles, and rectangles)
  - **Native SwiftUI Text Box (`T`)** with Font, Bold, Italic, Underline, Size, Color, and full iPad / Bluetooth / Universal Control keyboard support
  - **Direct 1-Tap Photo Album** button + **Silky-Smooth Bezier Laser Pointer**
- **Pixel-Exact Goodnotes Lasso + Screenshot Preview (`v1.3.0`):** Circle any strokes or area to **Screenshot (with preview before AirDrop / WhatsApp / Copy)**, **Copy**, **Cut**, **Paste**, **Duplicate**, **Move**, **Resize**, **Change Color**, or **Delete**
- **Paper Backgrounds:** Mix **White, Yellowish, or Dark** paper with **Empty, Lined, Dotted, or Grid** patterns + live **Line Height / Dot Spacing / Grid Size** slider (literal ink colors on Dark paper!)
- **iCloud Drive Folder + Settings Sync (`v1.3.0`):** Link a real folder in **iCloud Drive** (`TeachCanvas Notes`) — saves all notebooks AND your **`settings.json`** (12 colors, 3 size slots, line styles, toolbar preferences) across app updates and across iPads!

## How to Run on Your iPad (No Xcode Needed)
1. Install Apple's free **Swift Playgrounds** app from the iPad App Store.
2. Download `TeachCanvas-v1.3.0.swiftpm.zip` from your Google Drive **`TeachCanvas`** folder onto your iPad in **Files** and tap to unzip `TeachCanvas.swiftpm`.
3. Tap **`TeachCanvas.swiftpm`** to open it in **Swift Playgrounds**, then tap **Run** (`▶`).
4. Tap **"Link iCloud Drive Folder"** in the Library bar and pick your existing notes folder — all your notes **and** custom settings load immediately!
