/**
 * 断点类型工具类：严格基于系统 WidthBreakpoint 枚举返回值，禁止字符串混用。
 */
export class BreakpointType<T> {
  sm: T;
  md?: T;
  lg?: T;
  xl?: T;

  constructor(sm: T, md?: T, lg?: T, xl?: T) {
    this.sm = sm;
    this.md = md;
    this.lg = lg;
    this.xl = xl;
  }

  getValue(breakpoint: WidthBreakpoint): T {
    switch (breakpoint) {
      case WidthBreakpoint.WIDTH_XL:
        return this.xl ?? this.lg ?? this.md ?? this.sm;
      case WidthBreakpoint.WIDTH_LG:
        return this.lg ?? this.md ?? this.sm;
      case WidthBreakpoint.WIDTH_MD:
        return this.md ?? this.sm;
      default:
        return this.sm;
    }
  }
}

export function breakpointType<T>(
  sm: T,
  md?: T,
  lg?: T,
  xl?: T
): BreakpointType<T> {
  return new BreakpointType<T>(sm, md, lg, xl);
}
