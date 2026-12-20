// Theme.ets
// 统一视觉规范：语义化颜色资源 + 字号 + 间距 + 圆角。
// 颜色统一走 app.color.* 资源，系统深色模式生效时自动切换 dark/element/color.json。

export class Theme {
  // ===== 颜色（语义化资源）=====
  static readonly PRIMARY: Resource = $r('app.color.primary');
  static readonly PRIMARY_DARK: Resource = $r('app.color.primary_dark');
  static readonly PRIMARY_LIGHT: Resource = $r('app.color.primary_light');
  static readonly ACCENT: Resource = $r('app.color.accent');
  static readonly ACCENT_LIGHT: Resource = $r('app.color.accent_light');
  static readonly WARNING: Resource = $r('app.color.warning');
  static readonly WARNING_LIGHT: Resource = $r('app.color.warning_light');
  static readonly DANGER: Resource = $r('app.color.danger');
  static readonly DANGER_LIGHT: Resource = $r('app.color.danger_light');
  static readonly SUCCESS: Resource = $r('app.color.success');
  static readonly SUCCESS_LIGHT: Resource = $r('app.color.success_light');
  static readonly TEXT: Resource = $r('app.color.text_primary');
  static readonly TEXT_SECONDARY: Resource = $r('app.color.text_secondary');
  static readonly TEXT_HINT: Resource = $r('app.color.text_hint');
  static readonly DIVIDER: Resource = $r('app.color.divider');
  static readonly BG: Resource = $r('app.color.bg');
  static readonly CARD: Resource = $r('app.color.card');
  static readonly INPUT_BG: Resource = $r('app.color.input_bg');
  static readonly HEADER_BG: Resource = $r('app.color.header_bg');
  static readonly HEADER_TEXT: Resource = $r('app.color.header_text');
  static readonly ON_PRIMARY: Resource = $r('app.color.on_primary');
  static readonly MASK: Resource = $r('app.color.mask');
  static readonly OVERLAY: Resource = $r('app.color.overlay');
  static readonly TAB_BG: Resource = $r('app.color.tab_bg');
  // 与 TAB_BG 同色但完全透明：用于渐变淡出，避免渐变到透明黑产生灰带
  static readonly TAB_BG_TRANSPARENT: Resource = $r('app.color.tab_bg_transparent');
  // 悬浮胶囊页签底部渐变遮罩色（页面背景色的半透明版本）
  static readonly TAB_GRADIENT_MASK: Resource = $r('app.color.tab_gradient_mask');
  // 菜单按钮按压光晕（主色不同透明度，随深浅色模式资源自动适配）
  static readonly PRIMARY_HALO_START: Resource = $r('app.color.primary_halo_start');
  static readonly PRIMARY_HALO_MID: Resource = $r('app.color.primary_halo_mid');
  static readonly PRIMARY_HALO_END: Resource = $r('app.color.primary_halo_end');

  // ===== 字号 =====
  static readonly FS_TITLE: number = 20;
  static readonly FS_H2: number = 16;
  static readonly FS_BODY: number = 14;
  static readonly FS_SMALL: number = 12;
  static readonly FS_TINY: number = 11;

  // ===== 间距 =====
  static readonly SP_SM: number = 8;
  static readonly SP_MD: number = 12;
  static readonly SP_LG: number = 16;
  static readonly SP_XL: number = 24;

  // ===== 原生悬浮栏尺寸 =====
  // 顶栏内容高度、顶栏底部渐变模糊过渡高度、底部悬浮胶囊 Tab 栏高度与最小边距
  // 尺寸与官方 HdsTabs 悬浮胶囊规范一致：胶囊高度 56vp、距底部默认 28vp
  // 顶部强调型大标题栏：遵循官方标题栏规范（状态栏避让 + 56vp 标题区 + 8vp 底部渐变过渡）
  static readonly HEADER_HEIGHT: number = 56;
  static readonly HEADER_FADE: number = 8;
  static readonly TAB_BAR_HEIGHT: number = 56;
  static readonly TAB_BAR_MARGIN: number = 28;

  // ===== 圆角（全应用统一三级圆角，禁止再写零散数值）=====
  // LG 16：卡片、大容器、图片；MD 12：按钮、输入框、分段控件轨道、子面板；SM 8：标签、徽标、嵌套选项
  static readonly RADIUS_LG: number = 16;
  static readonly RADIUS_MD: number = 12;
  static readonly RADIUS_SM: number = 8;
}
