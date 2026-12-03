import { ConnectedPosition, OverlayModule } from '@angular/cdk/overlay';
import { NgTemplateOutlet } from '@angular/common';
import { Component, ElementRef, computed, input, output, signal, viewChild } from '@angular/core';
import { TranslateModule } from '@ngx-translate/core';
import { NzButtonModule } from 'ng-zorro-antd/button';
import { NzInputModule } from 'ng-zorro-antd/input';

export interface ReviewPeriodOption {
  id: number;
  name: string | null;
  status?: string;
  startDate?: string | null;
  endDate?: string | null;
}

let nextPickerId = 0;

@Component({
  selector: 'app-review-period-picker',
  standalone: true,
  imports: [OverlayModule, NgTemplateOutlet, TranslateModule, NzButtonModule, NzInputModule],
  templateUrl: './review-period-picker.component.html',
  styleUrl: './review-period-picker.component.scss'
})
export class ReviewPeriodPickerComponent {
  readonly periods = input.required<readonly ReviewPeriodOption[]>();
  readonly value = input<number | null>(null);
  readonly valueChange = output<number | null>();
  readonly fallbackPeriod = input<ReviewPeriodOption | null>(null);
  readonly allPeriods = input(false);
  readonly statusStyle = input<'none' | 'parentheses' | 'dot'>('none');
  readonly unnamedLabel = input('-');
  readonly placeholder = input('');
  readonly disabled = input(false);
  readonly loading = input(false);
  readonly inputId = input<string>();
  readonly required = input(false);
  readonly invalid = input(false);
  readonly describedBy = input<string | null>(null);

  private readonly trigger = viewChild.required('trigger', { read: ElementRef<HTMLButtonElement> });
  private readonly search = viewChild('search', { read: ElementRef<HTMLInputElement> });
  private readonly list = viewChild('list', { read: ElementRef<HTMLElement> });
  readonly open = signal(false);
  readonly query = signal('');
  readonly activeIndex = signal(-1);
  readonly popupWidth = signal(0);
  readonly listId = `review-period-options-${++nextPickerId}`;
  readonly positions: ConnectedPosition[] = [
    { originX: 'start', originY: 'bottom', overlayX: 'start', overlayY: 'top', offsetY: 4 },
    { originX: 'start', originY: 'top', overlayX: 'start', overlayY: 'bottom', offsetY: -4 }
  ];

  private readonly available = computed(() => {
    const periods = this.periods();
    const fallback = this.fallbackPeriod();
    return fallback && !periods.some(period => period.id === fallback.id) ? [...periods, fallback] : periods;
  });
  readonly selected = computed(() => this.available().find(period => period.id === this.value()));
  readonly matches = computed(() => {
    const term = this.query().trim().toLowerCase();
    return this.available().filter(period => !term || [period.name, period.startDate?.slice(0, 4), period.endDate?.slice(0, 4)]
      .some(value => value?.toLowerCase().includes(term)));
  });
  readonly items = computed(() => [
    ...(this.allPeriods() && !this.query().trim() ? [null] : []), ...this.matches()
  ]);

  show(): void {
    if (this.disabled() || this.loading()) return;
    this.popupWidth.set(this.trigger().nativeElement.offsetWidth);
    this.open.set(true);
    const selected = this.items().findIndex(period => (period?.id ?? null) === this.value());
    this.activeIndex.set(selected >= 0 ? selected : this.items().length ? 0 : -1);
  }

  focusSearch(): void {
    queueMicrotask(() => {
      if (this.open()) {
        this.search()?.nativeElement.focus();
        this.scrollToActive();
      }
    });
  }

  close(restoreFocus = false): void {
    this.open.set(false);
    this.query.set('');
    this.activeIndex.set(-1);
    if (restoreFocus) this.trigger().nativeElement.focus();
  }

  dismissOutside(event: MouseEvent): void {
    if (!this.trigger().nativeElement.contains(event.target as Node)) this.close();
  }

  searchFor(value: string): void {
    this.query.set(value);
    this.activeIndex.set(this.items().length ? 0 : -1);
    const list = this.list()?.nativeElement;
    if (list) list.scrollTop = 0;
  }

  select(period: ReviewPeriodOption | null): void {
    if (!this.open() || this.disabled() || this.loading()) return;
    const id = period?.id ?? null;
    this.close(true);
    if (id !== this.value()) this.valueChange.emit(id);
  }

  onSearchKey(event: KeyboardEvent): void {
    if (event.isComposing) return;
    const items = this.items();
    if (event.key === 'Tab') {
      this.close(true);
    } else if (event.key === 'Escape') {
      event.preventDefault();
      event.stopPropagation();
      this.close(true);
    } else if (event.key === 'Enter') {
      event.preventDefault();
      if (this.activeIndex() >= 0 && this.activeIndex() < items.length) this.select(items[this.activeIndex()]);
    } else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault();
      if (!items.length) return;
      const current = this.activeIndex();
      this.activeIndex.set(event.key === 'ArrowDown' ? Math.min(current + 1, items.length - 1) : Math.max(current - 1, 0));
      this.scrollToActive();
    }
  }

  private scrollToActive(): void {
    this.list()?.nativeElement.children.item(this.activeIndex())?.scrollIntoView({ block: 'nearest' });
  }
}
