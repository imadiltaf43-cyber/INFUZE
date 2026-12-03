---
name: Infuzion Intelligence
colors:
  surface: '#f8f9ff'
  surface-dim: '#cbdbf5'
  surface-bright: '#f8f9ff'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#eff4ff'
  surface-container: '#e5eeff'
  surface-container-high: '#dce9ff'
  surface-container-highest: '#d3e4fe'
  on-surface: '#0b1c30'
  on-surface-variant: '#46464d'
  inverse-surface: '#213145'
  inverse-on-surface: '#eaf1ff'
  outline: '#77767e'
  outline-variant: '#c7c5ce'
  surface-tint: '#585c7d'
  primary: '#000000'
  on-primary: '#ffffff'
  primary-container: '#141936'
  on-primary-container: '#7d82a5'
  inverse-primary: '#c0c4ea'
  secondary: '#0051d5'
  on-secondary: '#ffffff'
  secondary-container: '#316bf3'
  on-secondary-container: '#fefcff'
  tertiary: '#000000'
  on-tertiary: '#ffffff'
  tertiary-container: '#07006c'
  on-tertiary-container: '#7073ff'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#dee0ff'
  primary-fixed-dim: '#c0c4ea'
  on-primary-fixed: '#141936'
  on-primary-fixed-variant: '#404564'
  secondary-fixed: '#dbe1ff'
  secondary-fixed-dim: '#b4c5ff'
  on-secondary-fixed: '#00174b'
  on-secondary-fixed-variant: '#003ea8'
  tertiary-fixed: '#e1e0ff'
  tertiary-fixed-dim: '#c0c1ff'
  on-tertiary-fixed: '#07006c'
  on-tertiary-fixed-variant: '#2f2ebe'
  background: '#f8f9ff'
  on-background: '#0b1c30'
  surface-variant: '#d3e4fe'
typography:
  display-hero:
    fontFamily: Plus Jakarta Sans
    fontSize: 36px
    fontWeight: '800'
    lineHeight: 44px
    letterSpacing: -0.03em
  display-hero-mobile:
    fontFamily: Plus Jakarta Sans
    fontSize: 28px
    fontWeight: '800'
    lineHeight: 36px
    letterSpacing: -0.025em
  headline-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 24px
    fontWeight: '700'
    lineHeight: 32px
    letterSpacing: -0.02em
  headline-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 20px
    fontWeight: '700'
    lineHeight: 28px
    letterSpacing: -0.015em
  headline-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 16px
    fontWeight: '600'
    lineHeight: 24px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 15px
    fontWeight: '400'
    lineHeight: 22px
  body-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  body-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
  label-caps:
    fontFamily: Plus Jakarta Sans
    fontSize: 10px
    fontWeight: '700'
    lineHeight: 14px
    letterSpacing: 0.08em
  label-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 12px
    fontWeight: '600'
    lineHeight: 16px
  label-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 11px
    fontWeight: '500'
    lineHeight: 14px
rounded:
  sm: 0.5rem
  DEFAULT: 1rem
  md: 1.5rem
  lg: 2rem
  xl: 3rem
  full: 9999px
spacing:
  gutter: 1rem
  gutter-mobile: 0.75rem
  margin: 1.5rem
  margin-mobile: 1rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 0.875rem
  space-lg: 1.25rem
  space-xl: 1.75rem
---

## Brand & Style

This design system expresses high-velocity precision, modern intelligence, and data-backed authority. Built for influencer marketers, brands, and creators orchestrating multi-channel global campaigns, the interface balances executive professionalism with cutting-edge tech fluency.

The aesthetic fuses **Precision Corporate Modernism** with subtle **Frosted Glassmorphism**:
- Ultra-crisp, light-canvas backgrounds with deep structural ink-navy accents.
- Polished, razor-sharp metric cards with translucent surfaces and thin, luminous borders.
- Restrained visual treatments with zero unwanted halos, muddy glows, or hyper-saturated bloom.
- Confident, punchy royal blue and violet cues that signal AI automation, optimization gains, and real-time activity.
- Compact, high-utility data density optimized for mobile dashboards, campaign monitors, and roster management.

## Colors

The palette establishes an authoritative visual hierarchy through high contrast and controlled saturation:

- **Primary Deep Navy (`#0A0F2C`)**: Used for primary action containers, heavy structural branding, primary headers, and high-impact CTA buttons. A secondary deep navy tone (`#10194E`) serves as an elevated dark surface or card background in dark modules.
- **Electric Royal Blue (`#2563EB`)**: Signals real-time intelligence, active links, primary focal badges, and dynamic progress trackers.
- **Vibrant Violet Accent (`#6366F1` & `#8B5CF6`)**: Distinguishes AI-generated predictions, ROI forecast indicators, and automated scoring metrics.
- **Surface & Canvas (`#FFFFFF` to `#F8FAFC`)**: Crisp, immaculate white foundation complemented by neutral cool slate (`#64748B`) for body text and low-emphasis metadata.
- **Subtle Structural Borders (`#E2E8F0` and `#EEF2F6`)**: Define tight boundaries without adding visual clutter.

## Typography

The typography uses **Plus Jakarta Sans** across all hierarchies to maintain a modern, geometric, and clean tech atmosphere. 

- **Display & Headings**: Set with tight negative tracking (`-0.01em` to `-0.03em`) and confident weights (`700` and `800`) to emphasize platform authority and executive punchiness.
- **Micro-Copy & Eyebrows**: Utilize `label-caps` transformed to uppercase with positive letter spacing (`0.08em`) to demarcate AI engines, status badges, and campaign category tags.
- **Numbers & KPI Metrics**: Always render with tabular or proportional figures, bold weights (`700`), and tight line heights for immediate readability within compact cards.

## Layout & Spacing

The layout model is architected for dense, scan-friendly mobile experiences with responsive desktop extensibility:

- **Mobile (Base)**: Single-column layout framed by a strict `1rem` outer canvas margin (`margin-mobile`). Vertical rhythm is anchored on a tight 4px baseline scale (`space-xs` = 4px, `space-sm` = 8px, `space-md` = 14px, `space-lg` = 20px, `space-xl` = 28px).
- **Tablet & Desktop**: Adapts to a 12-column fluid grid with `1.5rem` margins and `1rem` gutters. Metric cards stack in 2-column or 4-column arrays.
- **Component Breathing Room**: Metric pills and badges maintain compact inner padding (`space-xs` vertically by `space-sm` or `space-md` horizontally) to maximize viewport data density.

## Elevation & Depth

Visual depth is achieved through layered lightness, translucent glass surfaces, and restrained, directional drop shadows:

- **Zero-Bloom Principle**: All graphical assets (including the signature global intelligence globe, node networks, and avatars) maintain crisp, unblurred edges without outer glow, radioactive backlights, or chromatic bloom.
- **Primary CTAs**: Dark navy buttons use a refined directional ambient shadow: `0 8px 20px -4px rgba(10, 15, 44, 0.24)`.
- **Glassmorphic Cards**: Backgrounds utilize `rgba(255, 255, 255, 0.85)` with an `8px` backdrop blur, grounded by a crisp `1px` border of `rgba(226, 232, 240, 0.8)`.
- **Floating Badges & Orbiting Chips**: Use a crisp micro-shadow: `0 2px 8px rgba(10, 15, 44, 0.08)` over an opaque white or translucent tinted background.
- **Level Stacking**:
  - `Level 0`: Canvas background (`#FFFFFF` to `#F8FAFC`).
  - `Level 1`: Surface cards with `1px` subtle border and `0 1px 3px rgba(10, 15, 44, 0.04)`.
  - `Level 2`: Interactive cards, popovers, and floating nodes with `0 8px 24px -4px rgba(10, 15, 44, 0.08)`.

## Shapes

The design system embraces a high-modern pill and soft-rectangle geometry:

- **Interactive CTAs & Pills**: Pill-shaped (`border-radius: 9999px`) for high-level action buttons, AI intelligence status banners, filter chips, and metric indicators.
- **Data & Intelligence Cards**: Smooth, friendly rounding using `1.25rem` (`20px`) for major analytical containers, and `0.75rem` (`12px`) for sub-cards and metric tiles.
- **Avatars & Orbiting Nodes**: Circular avatars (`border-radius: 50%`) with `1.5px` solid white borders to separate portraits crisply against graphical backgrounds.

## Components

### Buttons
- **Primary Action**: Deep navy (`#0A0F2C`) fill, pure white text (`#FFFFFF`), full pill radius (`9999px`), bold weight (`600`), accompanied by inline directional icons (e.g., arrow). Generates soft navy shadow on resting state, scaling slightly (`0.98`) on tap.
- **Secondary / Ghost**: White fill with `1.5px` border in `#E2E8F0`, deep navy text, or transparent background with electric royal blue text.

### Intelligence Banners & Chips
- **AI Intelligence Pill**: Translucent tinted violet-blue surface (`#EEF2FF`), subtle border (`#C7D2FE`), containing an electric blue live status dot (`#2563EB`) and uppercase tracking typography.
- **Metric Filter Chips**: Pill shapes with active states filled in royal blue (`#2563EB`) or deep navy, and inactive states in slate tint (`#F1F5F9`) with slate-gray typography (`#64748B`).

### Data Visualization & Metric Cards
- **Stat Cards**: White background, `1px` border (`#E2E8F0`), housing KPI headlines, secondary trend indicators (green for positive ROAS, electric blue for volume), and micro-sparklines.
- **Orbiting Network Badges**: Miniaturized cards with creator avatar, social channel icon tag (Instagram, YouTube, TikTok), and connected hairline vector paths (`rgba(99, 102, 241, 0.35)`).

### Input Fields
- **Search & Campaign Configuration**: Minimalist white container with `1.5px` border in `#E2E8F0`, shifting to `#2563EB` upon focus. Subtle inner placeholder text in `#94A3B8`.

### Checkboxes & Toggle Switches
- **Switches**: Pill track (`#E2E8F0`), animating to `#2563EB` on active toggle, with clean white circular thumb and crisp micro-shadow.