/**
 * 异步请求代次保护器：在页面隐藏、销毁或切换通道时作废在途请求，防止过期响应回写 UI。
 */
export class ShuYoAsyncRequestGuard {
  private active: boolean = true;
  private generation: number = 0;

  activate(): void {
    this.active = true;
  }

  deactivate(): number {
    this.active = false;
    this.generation++;
    return this.generation;
  }

  begin(): number {
    this.generation++;
    return this.generation;
  }

  invalidate(): number {
    this.generation++;
    return this.generation;
  }

  isCurrent(gen: number): boolean {
    return this.active && gen === this.generation;
  }

  isActive(): boolean {
    return this.active;
  }

  currentGeneration(): number {
    return this.generation;
  }
}
