// Theme.ets
// 统一视觉规范：品牌色、字号、间距。使用静态常量而非资源引用，便于快速预览。
export class Theme {
    static readonly PRIMARY: string = '#1565C0';
    static readonly PRIMARY_DARK: string = '#0D47A1';
    static readonly PRIMARY_LIGHT: string = '#E8F1FB';
    static readonly ACCENT: string = '#00897B';
    static readonly ACCENT_LIGHT: string = '#E0F2F1';
    static readonly WARNING: string = '#EF6C00';
    static readonly DANGER: string = '#C62828';
    static readonly SUCCESS: string = '#2E7D32';
    static readonly TEXT: string = '#212121';
    static readonly TEXT_SECONDARY: string = '#616161';
    static readonly TEXT_HINT: string = '#9E9E9E';
    static readonly DIVIDER: string = '#ECEFF1';
    static readonly BG: string = '#F5F7FA';
    static readonly CARD: string = '#FFFFFF';
    static readonly FS_TITLE: number = 20;
    static readonly FS_H2: number = 16;
    static readonly FS_BODY: number = 14;
    static readonly FS_SMALL: number = 12;
    static readonly FS_TINY: number = 11; // 原 10fp 偏小，上调至 11fp 提升可读性；单位 fp 会随系统字体缩放
    static readonly SP_SM: number = 8;
    static readonly SP_MD: number = 12;
    static readonly SP_LG: number = 16;
    static readonly SP_XL: number = 24;
}
