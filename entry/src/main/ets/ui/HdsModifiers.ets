export const DOCK_SIDE_MARGIN = 16;
export const DOCK_BAR_HEIGHT = 56;
export const MINI_STACKED_HEIGHT = 48;
export const DOCK_GAP = 10;

// Unified App-Wide Corner-Radius Design Tokens
export const RADIUS_SHEET = 28;      // Bottom modal sheets
export const RADIUS_CARD = 18;       // Major surface cards & drawers
export const RADIUS_COVER = 16;      // Playlist / Album / Chart / Player covers
export const RADIUS_ROW_COVER = 10;  // Song list row thumbnails
export const RADIUS_PILL = 18;       // Pills, filter chips, action capsules

export class OpticalGlassModifier implements AttributeModifier<CommonAttribute> {
  interactive: boolean;
  fallbackBg: string;

  constructor(interactive: boolean = true, fallbackBg: string = '#5C222524') {
    this.interactive = interactive;
    this.fallbackBg = fallbackBg;
  }

  applyNormalAttribute(instance: CommonAttribute): void {
    // Note: Per HarmonyOS ArkUI spec, uiMaterial.ImmersiveMaterial only takes effect inside Navigation TitleBar
    // and Tabs TabBar subtrees (calling it on page-body containers renders transparent).
    // Use calibrated Kawase backgroundEffect + subtle capsule specular rim to match HdsTabs IMMERSIVE glass seamlessly.
    instance.backgroundEffect({
      radius: 46,
      saturation: 1.55,
      brightness: 0.98,
      color: this.fallbackBg
    });
    instance.border({
      width: 0.7,
      color: '#2EFFFFFF'
    });
  }
}
