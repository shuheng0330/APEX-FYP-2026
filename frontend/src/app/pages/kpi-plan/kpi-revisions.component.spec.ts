import { ComponentFixture, TestBed, fakeAsync, tick } from '@angular/core/testing';
import { By } from '@angular/platform-browser';
import { NzSelectComponent } from 'ng-zorro-antd/select';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { TranslateModule, TranslateService } from '@ngx-translate/core';
import { NzModalService } from 'ng-zorro-antd/modal';
import { NZ_ICONS } from 'ng-zorro-antd/icon';
import { CloseOutline, DownOutline, LoadingOutline } from '@ant-design/icons-angular/icons';
import { EventEmitter } from '@angular/core';
import { of, Subject } from 'rxjs';
import { KpiRevisionsComponent } from './kpi-revisions.component';
import { KpiRevisionService } from '../../services/kpi-revision.service';
import { AuthService } from '../../services/auth.service';
import { KpiRevision } from '../../models/kpi-revision.model';
import { revisionFixture, revisionPlan } from './kpi-revision.test-data';
import { reviewLayout } from './review-navigation.test-layout';

describe('KPI revision review queue and amendment controls', () => {
  let fixture: ComponentFixture<KpiRevisionsComponent>; let page: KpiRevisionsComponent;
  let api: jasmine.SpyObj<KpiRevisionService>; let modal: jasmine.SpyObj<NzModalService>; let permissions: string[];
  const access = { reviewPeriodId: 4, reviewPeriodName: 'Annual Review', periodStatus: 'OPEN' as const,
    enabled: false, closeDate: null, available: false, expired: false, changedAt: null, changedBy: null };
  beforeEach(async () => {
    permissions = [];
    api = jasmine.createSpyObj<KpiRevisionService>('api', ['periods', 'plans', 'list', 'access', 'saveAccess']);
    api.periods.and.returnValue(of([{ id: 3, name: 'Previous', status: 'CLOSED', startDate: null, endDate: null, kpiSetupDeadline: null },
      { id: 4, name: 'Open Review', status: 'OPEN', startDate: null, endDate: null, kpiSetupDeadline: null }]));
    api.plans.and.returnValue(of([])); api.list.and.returnValue(of([revisionFixture()])); api.access.and.returnValue(of(access));
    api.saveAccess.and.returnValue(of({ ...access, enabled: true, available: true }));
    modal = jasmine.createSpyObj<NzModalService>('modal', ['confirm']);
    TestBed.configureTestingModule({ imports: [KpiRevisionsComponent, TranslateModule.forRoot()], providers: [provideNoopAnimations(),
      { provide: KpiRevisionService, useValue: api }, { provide: AuthService, useValue: { userId: 'superior', hasRole: (p: string) => permissions.includes(p) } },
      { provide: NZ_ICONS, useValue: [CloseOutline, DownOutline, LoadingOutline] }] });
    TestBed.overrideProvider(NzModalService, { useValue: modal }); await TestBed.compileComponents();
  });
  function start() { fixture = TestBed.createComponent(KpiRevisionsComponent); page = fixture.componentInstance; fixture.detectChanges(); }
  it('retains unavailable-notification guidance outside the heading row', () => {
    start(); page.target.unavailable = true; fixture.detectChanges();
    const notice: HTMLElement = fixture.nativeElement.querySelector('app-notification-target');
    expect(notice.querySelector('[role="status"]')?.textContent).toContain('NOTIFICATIONS.TARGET_UNAVAILABLE');
    expect(notice.querySelector('button')?.textContent).toContain('NOTIFICATIONS.RETURN_WORKSPACE');
    expect(fixture.nativeElement.querySelector('.revision-queue-heading').contains(notice)).toBeFalse();
  });
  it('retains unavailable-notification guidance outside the heading row', () => {
    start(); page.target.unavailable = true; fixture.detectChanges();
    const notice: HTMLElement = fixture.nativeElement.querySelector('app-notification-target');
    expect(notice.querySelector('[role="status"]')?.textContent).toContain('NOTIFICATIONS.TARGET_UNAVAILABLE');
    expect(notice.querySelector('button')?.textContent).toContain('NOTIFICATIONS.RETURN_WORKSPACE');
    expect(fixture.nativeElement.querySelector('.revision-queue-heading').contains(notice)).toBeFalse();
  });
  for (const superior of [false, true]) {
    it(`aligns the ${superior ? 'Superior' : 'organisation'} heading and compact Refresh across viewport sizes`, () => {
      const translate = TestBed.inject(TranslateService);
      translate.setTranslation('en', { KPI_REVISIONS: { TITLE: 'KPI Revisions', INDIVIDUAL_TITLE: 'Individual KPI Revisions',
        HELP: 'Arrange changes to confirmed KPI Plans.', SUPERIOR_HELP: 'Prepare or approve changes to employee plans.', REFRESH: 'Refresh' } }); translate.use('en');
      fixture = TestBed.createComponent(KpiRevisionsComponent); page = fixture.componentInstance;
      fixture.componentRef.setInput('superiorOnly', superior); fixture.componentRef.setInput('sharedPeriod', superior);
      if (superior) fixture.componentRef.setInput('periodId', 4);
      fixture.detectChanges();
      expect(fixture.nativeElement.querySelector('.revision-queue-heading app-notification-target')).toBeNull();
      expect(fixture.nativeElement.querySelectorAll('.revision-filters:not(.employee-filters) > .field').length).toBe(superior ? 2 : 3);
      const refresh: HTMLButtonElement = fixture.nativeElement.querySelector('.revision-refresh');
      expect(refresh.tabIndex).toBe(0); expect(refresh.disabled).toBeFalse();
      for (const width of [360, 768, 1440]) {
        const layout = reviewLayout(fixture.nativeElement, width);
        try {
          const heading = layout.root.querySelector<HTMLElement>('.revision-queue-heading')!;
          const title = heading.querySelector('h3')!.getBoundingClientRect();
          expect(Math.abs(title.left - heading.getBoundingClientRect().left)).toBeLessThan(2);
          const button = layout.root.querySelector<HTMLElement>('.revision-refresh')!.getBoundingClientRect();
          const filters = layout.root.querySelector<HTMLElement>('.revision-filters')!;
          expect(button.width).toBeLessThan(160);
          expect(Math.abs(button.right - filters.getBoundingClientRect().right)).toBeLessThan(2);
          expect(filters.scrollWidth).toBeLessThanOrEqual(filters.clientWidth + 1);
          expect(heading.scrollWidth).toBeLessThanOrEqual(heading.clientWidth + 1);
        } finally { layout.remove(); }
      }
      api.list.calls.reset(); refresh.click(); expect(api.list).toHaveBeenCalled();
      page.busy = true; fixture.detectChanges(); expect(refresh.disabled).toBeTrue();
    });
  }
  it('selects an Open period and scopes both plans and revisions to it', () => {
    start(); expect(page.periodId).toBe(4); expect(api.plans).toHaveBeenCalledWith(4); expect(api.list).toHaveBeenCalledWith(4);
    expect(api.access).not.toHaveBeenCalled();
  });
  it('loads amendment controls only with the amendment permission', () => {
    permissions = ['CAN_MANAGE_KPI_AMENDMENTS']; start(); expect(api.access).toHaveBeenCalledWith(4); expect(page.enabled).toBeFalse();
    expect(fixture.nativeElement.textContent).toContain('KPI_REVISIONS.ACCESS_DISABLED');
  });
  it('confirms and saves access settings separately from the period configuration', () => {
    permissions = ['CAN_MANAGE_KPI_AMENDMENTS']; start(); page.enabled = true; page.closeDate = '2026-12-31'; page.saveAccess();
    const callback = modal.confirm.calls.mostRecent().args[0]?.nzOnOk;
    if (callback && !(callback instanceof EventEmitter)) callback(undefined);
    expect(api.saveAccess).toHaveBeenCalledWith(4, true, '2026-12-31'); expect(page.accessDirty).toBeFalse();
  });
  it('never writes amendment controls in a Closed period', () => {
    permissions = ['CAN_MANAGE_KPI_AMENDMENTS']; start(); page.access = { ...access, periodStatus: 'CLOSED' }; page.enabled = true;
    page.saveAccess(); expect(api.saveAccess).not.toHaveBeenCalled(); expect(modal.confirm).not.toHaveBeenCalled();
  });
  it('keeps the page locked until scoped loading finishes', () => {
    const pending = new Subject<KpiRevision[]>(); api.list.and.returnValue(pending); start();
    expect(page.busy).toBeTrue(); expect(page.locked).toBeTrue(); pending.next([]); pending.complete(); expect(page.busy).toBeFalse();
  });
  it('filters revision states without changing the selected period', () => {
    start(); page.revisions.push(revisionFixture({ id: 3, status: 'RETURNED' })); page.filter = 'RETURNED';
    expect(page.visibleRevisions.map(r => r.id)).toEqual([3]); expect(page.periodId).toBe(4);
  });
  it('supports employee and level filtering for HR Individual revision requests', () => {
    start(); page.revisions.push(revisionFixture({ id: 8, level: 'INDIVIDUAL', employeeName: 'Bob', status: 'PENDING_APPROVAL' }));
    page.plans = [revisionPlan(), revisionPlan({ id: 4, level: 'INDIVIDUAL', employeeName: 'Bob', status: 'APPROVED' })];
    page.level = 'INDIVIDUAL'; page.search = 'bob'; page.filter = 'PENDING_APPROVAL';
    expect(page.visibleRevisions.map(r => r.id)).toEqual([8]); expect(page.summaryPlans.map(p => p.id)).toEqual([1]);
    expect(page.individualPlans.map(p => p.id)).toEqual([4]);
  });
  it('uses the Superior shared-period queue without loading HR controls or confirmed plans', () => {
    permissions = ['CAN_MANAGE_KPI_AMENDMENTS', 'CAN_REVIEW_INDIVIDUAL_KPI'];
    fixture = TestBed.createComponent(KpiRevisionsComponent); page = fixture.componentInstance;
    fixture.componentRef.setInput('superiorOnly', true); fixture.componentRef.setInput('sharedPeriod', true); fixture.componentRef.setInput('periodId', 4);
    fixture.detectChanges();
    expect(api.periods).not.toHaveBeenCalled(); expect(api.list).toHaveBeenCalledWith(4, 'INDIVIDUAL');
    expect(api.plans).not.toHaveBeenCalled(); expect(api.access).not.toHaveBeenCalled(); expect(page.canManageAccess).toBeFalse();
    page.revisions = [revisionFixture({ id: 8, level: 'INDIVIDUAL', revisionSuperiorId: 'superior' }),
      revisionFixture({ id: 9, level: 'INDIVIDUAL', revisionSuperiorId: 'someone-else' })];
    expect(page.visibleRevisions.map(r => r.id)).toEqual([8]);
    fixture.componentRef.setInput('periodId', 3); fixture.detectChanges(); expect(api.list).toHaveBeenCalledWith(3, 'INDIVIDUAL');
    expect(page.availableStatuses).toContain('PENDING_APPROVAL'); expect(page.availableStatuses).not.toContain('PENDING_MD_APPROVAL');
  });
  it('filters employees independently by recorded department and role with pagination and counts', () => {
    start(); page.plans = Array.from({ length: 12 }, (_, index) => revisionPlan({ id: index + 10,
      level: 'INDIVIDUAL', status: 'APPROVED', employeeName: 'Employee ' + index,
      departmentName: index < 11 ? 'IT' : 'Sales', roleName: index < 11 ? 'Engineer' : 'Executive' }));
    page.level = 'COMPANY'; page.search = 'does not match'; page.filter = 'CANCELLED';
    expect(page.individualPlans.length).toBe(12); expect(page.pagedEmployees.length).toBe(10);
    page.employeePage = 2; expect(page.pagedEmployees.length).toBe(2);
    page.employeeDepartment = 'IT'; page.employeeRole = 'Engineer'; page.employeeFiltersChanged();
    expect(page.employeePage).toBe(1); expect(page.filteredEmployees.length).toBe(11);
    page.employeeSearch = 'employee 10'; page.employeeFiltersChanged(); expect(page.filteredEmployees.length).toBe(1);
    expect(page.employeeDepartments).toEqual(['IT', 'Sales']); expect(page.employeeRoles).toEqual(['Engineer', 'Executive']);
    page.employeeSearch = 'missing'; expect(page.filteredEmployees.length).toBe(0);
  });
  it('resets employee filters on period changes without changing queue filters', async () => {
    start(); page.employeeSearch = 'Bob'; page.employeeDepartment = 'IT'; page.employeeRole = 'Engineer'; page.employeePage = 2;
    page.filter = 'CANCELLED'; await page.changePeriod(3);
    expect(page.employeeSearch).toBe(''); expect(page.employeeDepartment).toBe(''); expect(page.employeeRole).toBe('');
    expect(page.employeePage).toBe(1); expect(page.filter).toBe('CANCELLED');
  });
  it('passes loaded working revisions into row actions without loading employee history on render', () => {
    permissions = ['CAN_MANAGE_INDIVIDUAL_KPI_REVISIONS'];
    api.plans.and.returnValue(of([revisionPlan({ id: 1, level: 'INDIVIDUAL', status: 'APPROVED', employeeName: 'Bob' })]));
    api.list.and.returnValue(of([revisionFixture({ level: 'INDIVIDUAL', allowedActions: ['PREPARE'] })]));
    start(); expect(page.workingFor(1)?.id).toBe(2);
    expect(fixture.nativeElement.querySelectorAll('.employee-plans tbody tr').length).toBe(1);
    expect(fixture.nativeElement.textContent).toContain('KPI_REVISIONS.CONTINUE');
  });
  it('keeps custom-select controls outside their associated label elements', () => {
    start(); expect(fixture.nativeElement.querySelector('label nz-select')).toBeNull();
    expect(fixture.nativeElement.querySelector('label[for="revision-level"]')).not.toBeNull();
  });
  it('opens options from the control and arrow, and supports keyboard opening and closing', fakeAsync(() => {
    start(); tick(); fixture.detectChanges();
    const selectDebug = fixture.debugElement.query(By.css('nz-select[nzId="revision-level"]'));
    const select: NzSelectComponent = selectDebug.componentInstance;
    const host: HTMLElement = selectDebug.nativeElement;
    host.querySelector<HTMLElement>('.ant-select-selector')!.click(); tick(); fixture.detectChanges();
    expect(select.nzOpen).toBeTrue(); expect(document.querySelector('.ant-select-dropdown')).not.toBeNull();
    const top = host.querySelector('nz-select-top-control')!;
    top.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', keyCode: 27, bubbles: true })); tick(); fixture.detectChanges();
    expect(select.nzOpen).toBeFalse();
    host.querySelector<HTMLElement>('nz-select-arrow')!.click(); tick(); fixture.detectChanges(); expect(select.nzOpen).toBeTrue();
    top.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', keyCode: 27, bubbles: true })); tick(); fixture.detectChanges();
    top.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown', keyCode: 40, bubbles: true })); tick(); fixture.detectChanges();
    expect(select.nzOpen).toBeTrue();
    top.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', keyCode: 27, bubbles: true })); tick(); fixture.detectChanges();
  }));
});
