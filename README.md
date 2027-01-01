# LOGIC - Acrylic Calculator App

A beautiful, feature-rich calculator app built with Flutter featuring a stunning acrylic/glassmorphism design, dynamic fluid backgrounds, and comprehensive mathematical capabilities.

## App Overview

**LOGIC** is a multi-tool calculator application with the following modes:
- **Calculator** - Standard and scientific calculations
- **Converter** - Temperature, Weight, Currency conversions
- **Tip Calculator** - Bill splitting with tip percentages
- **BMI Calculator** - Body Mass Index with metric/imperial units

---

## UI Elements & Components

### 1. **Splash Screen**
- **App Icon Container** - Rounded square with shadow and accent glow
- **App Title** - "LOGIC" with wide letter spacing (32pt, weight 200)
- **Subtitle** - "LOGIC" (14pt, weight 300)
- **Loading Indicator** - Circular progress with accent color

### 2. **Top Bar / Mode Toggle**
- **Mode Selector** - Horizontal pill with animated sliding indicator
  - Tabs: Calculator, Convert, Tip, BMI
  - Animated slider with accent color
  - Horizontal scrolling for full text visibility
- **History Button** - Clock icon, toggles history overlay
- **Scientific Toggle** - Expand/collapse icons for scientific functions row
- **Settings Button** - Gear icon, opens settings bottom sheet

### 3. **Calculator Display**
- **Expression Text** - Shows current calculation (e.g., "2 + 3 × 4")
- **Result Display** - Large formatted number with live thousands separators
- **FittedBox** - Auto-scales to prevent overflow

### 4. **Scientific Functions Row**
- **Horizontal Scrollable List** - 30+ functions with gradient fade edges
- **Capsule Buttons** - Stadium-shaped with neumorphic depth
- **Categories**:
  - Trigonometric: sin, cos, tan, asin, acos, atan, sinh, cosh, tanh
  - Logarithmic: log, ln, log2, log10, exp, expm1
  - Power/Root: x², x³, xʸ, √, ∛, ʸ√x
  - Constants: π, e, φ, τ
  - Combinatorics: x!, nPr, nCr
  - Other: abs, mod, 10ˣ, 2ˣ, eˣ, round, floor, ceil, 1/x, %, ±

### 5. **Calculator Keypad**
- **4×5 Grid Layout** - Perfectly aligned columns
- **Button Types**:
  - **Numbers** (0-9) - Dark glass with subtle border
  - **Operators** (+, -, ×, ÷) - Accent-colored text
  - **Functions** (√, %, ⌫) - Medium glass
  - **Clear (AC)** - Light glass
  - **Equals (=)** - Selected accent with glow shadow
- **Haptic Feedback** - Light/medium impact based on button type
- **Press Animation** - Scale down with shadow change

### 6. **History Overlay**
- **Acrylic Panel** - Blurred background with border
- **Header** - Icon + "History" title + Clear All button
- **Empty State** - Icon + "No calculations yet" message
- **History Entries** - List with expression + formatted result
  - Fade opacity for older entries
  - Tap to recall into calculator
  - Right-aligned with chevron indicator

### 7. **Converter UI**
- **Category Tabs** - Temperature, Weight, Currency
- **From/To Displays** - Unit selector + value input
- **Swap Button** - Vertical arrows to swap units
- **Converter Keypad** - 4×4 grid matching calculator layout

### 8. **Tip Calculator**
- **Hero Card** - Per-person total with accent color
- **Split People** - Stepper with icon buttons
- **Tip Presets** - 10%, 15%, 18%, 20%, 25% pills
- **Custom Slider** - 0-50% with accent track
- **Bill Input** - Display with keypad
- **Quick Add Buttons** - +$10, +$20, +$50

### 9. **BMI Calculator**
- **Unit Toggle** - Metric (cm/kg) vs Imperial (ft,in/lbs)
- **Hero Score Card** - Large BMI number + category badge
- **Spectrum Bar** - Gradient with needle indicator
- **Height/Weight Steppers** - ± buttons + sliders
- **Healthy Range** - Calculated weight range display

### 10. **Settings Sheet (DraggableScrollableSheet)**
- **Handle Bar** - Drag indicator
- **App Color Section**
  - Live Preview - Mini calculator showing current theme
  - Theme Presets - 8 horizontal cards (OLED Black, White, Midnight, Royal, Crimson, Forest, Sunset, Paper)
  - Accent Color Swatches - 10 colors + custom picker
  - Background Color Swatches - 10 colors + custom picker
- **Number Formatting** - 5 format options with live preview
- **Display Options** - Fullscreen toggle with animated switch
- **About** - Version info

### 11. **Custom Color Picker Dialog**
- **SV Square** - Saturation/Value drag area
- **Hue Slider** - Horizontal gradient
- **Preview** - Side-by-side original vs new
- **Hex Input** - Text field with validation
- **Actions** - Cancel / Use Color

### 12. **Dynamic Fluid Background**
- **Animated Waves** - 6 layered waves with blur
- **Theme-Aware Colors** - Adapts to background/accent
- **Blend Modes** - Screen for dark, multiply for light
- **RepaintBoundary** - Optimized rendering

### 13. **Glass/Glassmorphism Components**
- **Glass Buttons** - Circular with neumorphic shadows
- **Glass Panels** - BackdropFilter with blur
- **Glass Icon Buttons** - 40×40 with active states
- **Glass Circle Buttons** - For steppers

---

## Color System

### AppTheme
- **Accent Color** - Primary brand color (default: white)
- **Background Color** - Canvas color (default: OLED black #000000)
- **Foreground** - Auto-computed (black/white based on background luminance)
- **Visible Accent** - Ensures contrast against background
- **On Accent** - Text color for accent-colored surfaces

### Presets (8)
1. **OLED Black** - #000000 bg + #FFFFFF accent
2. **White** - #FFFFFF bg + #000000 accent
3. **Midnight** - #0B1026 bg + #74B9FF accent
4. **Royal** - #1A0B2E bg + #B388FF accent
5. **Crimson** - #2A0508 bg + #FF6B6B accent
6. **Forest** - #06201A bg + #00D4AA accent
7. **Sunset** - #2B1206 bg + #F5A623 accent
6. **Paper** - #F4EFE6 bg + #E17055 accent

---

## Data Persistence

- **SharedPreferences** for:
  - Theme (accent + background)
  - Number format preference
  - Fullscreen mode
  - Custom colors (max 8)
  - Calculation history (max 100 entries)

---

## Technical Architecture

### State Management
- **ValueNotifier** for reactive theme/history
- **setState** for local UI state
- **AnimatedSwitcher** for mode transitions

### Performance Optimizations
- **RepaintBoundary** for fluid background
- **ValueListenableBuilder** for selective rebuilds
- **BouncingScrollPhysics** for smooth scrolling
- **AnimatedContainer/AnimatedScale** for 60fps animations

### Code Organization
- Single-file architecture (main.dart)
- Private classes prefixed with `_`
- Section comments with `────────────────────`
- Helper widgets at end of file

---

## Translucent background

Settings → App Color → **Translucent background** adds a panel-opacity
slider (0–100%, true 0 with no floor) and a backdrop-blur slider
(0–40 sigma). On Android, opacity 0% shows your real phone wallpaper
through the app; blur uses Android 12+ window blur-behind where the
device supports it. On web and other platforms a simulated gradient
backdrop is shown instead, and the settings copy says so. Opacity and
blur choices persist across restarts.

## Web preview

Pushes to `main` deploy a web preview to GitHub Pages:
https://adeyemidaniel3366-crypto.github.io/METIC/
(One-time setup: repository Settings → Pages → Source: GitHub Actions.)

## Build Information

- **Framework**: Flutter (Dart SDK `^3.10.7`)
- **Platform**: Android, iOS, Web, Desktop
- **Android SDK levels**: Flutter defaults (not pinned in the project)
- **Currency rates** in the converter are static approximations, not live rates.

---

## Usage

```bash
# Install dependencies
flutter pub get

# Run in debug mode
flutter run

# Build release APK
flutter build apk --release

# Build for web
flutter build web
```

---

## License

No license file is included yet; all rights reserved by the author
until one is added.
