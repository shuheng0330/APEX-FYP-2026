import { OverlayContainer } from '@angular/cdk/overlay';
import { ComponentFixture, TestBed } from '@angular/core/testing';
import { TranslateModule, TranslateService } from '@ngx-translate/core';
import { ReviewPeriodPickerComponent } from './review-period-picker.component';

describe('ReviewPeriodPickerComponent', () => {
  let fixture: ComponentFixture<ReviewPeriodPickerComponent>;
  let overlay: HTMLElement;
  let trigger: HTMLButtonElement;
  const periods = [
    { id: 4, name: 'Operations Review', status: 'OPEN', startDate: '2026-07-01', endDate: '2027-01-01' },
    { id: 2, name: 'January 2019', status: 'CLOSED' },
    { id: 7, name: 'Operations Archive', status: 'CLOSED', endDate: '2024-12-31' }
  ];

  beforeEach(() => {
    TestBed.configureTestingModule({ imports: [ReviewPeriodPickerComponent, TranslateModule.forRoot()] });
    const translate = TestBed.inject(TranslateService);
    translate.setTranslation('en', { REVIEW_PERIOD: { NO_MATCHING_PERIODS: 'No review periods found', STATUS: { CLOSED: 'Closed' } },
      TEAM_REVIEWS: { ALL_PERIODS: 'All Periods' } });
    translate.use('en');
    fixture = TestBed.createComponent(ReviewPeriodPickerComponent);
    fixture.componentRef.setInput('periods', periods);
    fixture.componentRef.setInput('value', 2);
    fixture.componentRef.setInput('statusStyle', 'parentheses');
    fixture.detectChanges();
    overlay = TestBed.inject(OverlayContainer).getContainerElement();
    trigger = fixture.nativeElement.querySelector('button');
  });

  const options = () => [...overlay.querySelectorAll('[role="option"]')].map(option => option.textContent!.trim());
  const search = () => overlay.querySelector<HTMLInputElement>('[role="combobox"]')!;
  async function open(): Promise<void> {
    trigger.click(); fixture.detectChanges(); await fixture.whenStable(); fixture.detectChanges();
  }
  function type(query: string): void {
    search().value = query;
    search().dispatchEvent(new Event('input', { bubbles: true }));
    fixture.detectChanges();
  }
  function key(value: string): void {
    search().dispatchEvent(new KeyboardEvent('keydown', { key: value, bubbles: true, cancelable: true }));
    fixture.detectChanges();
  }

  it('filters names and supplied date years without changing selection or input order', async () => {
    const change = jasmine.createSpy('change'); fixture.componentInstance.valueChange.subscribe(change);
    await open();
    expect(document.activeElement).toBe(search());
    expect(trigger.textContent).toContain('January 2019 (Closed)');
    type('  oPeRA ');
    expect(options().map(text => text.split(' (')[0])).toEqual(['Operations Review', 'Operations Archive']);
    type('027'); expect(options().length).toBe(1); expect(options()[0]).toContain('Operations Review');
    type('2019'); expect(options()).toEqual(['January 2019 (Closed)']);
    type('unknown'); expect(options()).toEqual([]);
    expect(overlay.textContent).toContain('No review periods found');
    key('Enter'); expect(change).not.toHaveBeenCalled();
    key('Escape'); expect(document.activeElement).toBe(trigger);
    await open(); expect(search().value).toBe(''); expect(options().length).toBe(3);
  });

  it('selects via keyboard once and preserves the null All Periods choice', async () => {
    fixture.componentRef.setInput('allPeriods', true); fixture.detectChanges();
    const change = jasmine.createSpy('change'); fixture.componentInstance.valueChange.subscribe(change);
    await open();
    key('ArrowUp'); key('ArrowUp'); key('Enter');
    expect(change).toHaveBeenCalledOnceWith(null);
    await open(); type('operations'); key('ArrowDown'); key('Enter');
    expect(change.calls.allArgs()).toEqual([[null], [7]]);
    expect(fixture.componentInstance.query()).toBe('');
  });

  it('clears the query on Tab and outside click without selecting', async () => {
    const change = jasmine.createSpy('change'); fixture.componentInstance.valueChange.subscribe(change);
    await open(); type('operations'); key('Tab'); expect(document.activeElement).toBe(trigger);
    await open(); expect(search().value).toBe(''); type('archive');
    document.body.click(); fixture.detectChanges();
    expect(fixture.componentInstance.open()).toBeFalse();
    expect(fixture.componentInstance.query()).toBe(''); expect(change).not.toHaveBeenCalled();
  });

  it('keeps the selected fallback and handles a long list without expanding the popup to full height', async () => {
    fixture.componentRef.setInput('periods', Array.from({ length: 30 }, (_, id) => ({ id, name: `Period ${id}` })));
    fixture.componentRef.setInput('fallbackPeriod', { id: 50, name: 'Linked 2018' });
    fixture.componentRef.setInput('value', 50); fixture.detectChanges();
    expect(trigger.textContent).toContain('Linked 2018');
    await open();
    const list = overlay.querySelector<HTMLElement>('[role="listbox"]')!;
    expect(list.scrollHeight).toBeGreaterThan(list.clientHeight);
    type('2018'); expect(options()).toEqual(['Linked 2018']);
    fixture.componentRef.setInput('disabled', true); fixture.detectChanges();
    expect(trigger.disabled).toBeTrue(); expect(search()).toBeNull();
  });
});
