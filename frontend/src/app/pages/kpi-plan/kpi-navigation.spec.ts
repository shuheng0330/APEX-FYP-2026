import { Router } from '@angular/router';
import { Subject } from 'rxjs';
import { SideMenuComponent } from '../../components/side-menu/side-menu.component';
import { AppTopHeaderComponent } from '../../components/app-top-header/app-top-header.component';
import { AuthService } from '../../services/auth.service';
import { EvaluationCycleService } from '../../services/evaluation-cycle.service';
import { routes } from '../../app.routes';

describe('Company KPI navigation', () => {
  it('separates Company management authority from annual administrative authority', () => {
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']);
    auth.hasRole.and.callFake(permission => permission === 'CAN_MANAGE_COMPANY_KPI');
    const menu = new SideMenuComponent(jasmine.createSpyObj<Router>('router', ['navigate']), auth);
    const management = menu.navItems.find(item => item.key === 'NAV.KPI_MANAGEMENT')!;
    const administration = menu.navItems.find(item => item.key === 'NAV.KPI_ADMINISTRATION')!;
    expect(menu.hasAccess(management)).toBeTrue(); expect(menu.hasAccess(administration)).toBeFalse();
    expect(management.children?.[0].route).toBe('/kpi-management/company-kpis');
    expect(administration.children?.some(item => item.route?.includes('company-kpis'))).toBeFalse();
  });
  it('uses KPI Management in the Company page header without loading legacy evaluation cycles', () => {
    const router = jasmine.createSpyObj<Router>('router', ['navigate'], { url: '/kpi-management/company-kpis', events: new Subject() });
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']); auth.hasRole.and.returnValue(false);
    const cycles = jasmine.createSpyObj<EvaluationCycleService>('cycles', ['getCurrentCycle']);
    const header = new AppTopHeaderComponent(router, auth); header.ngOnInit();
    expect(header.page).toEqual({ title: 'KPI_PLAN.COMPANY_TITLE', group: 'NAV.KPI_MANAGEMENT' });
    expect(cycles.getCurrentCycle).not.toHaveBeenCalled(); header.ngOnDestroy();
  });
});

describe('Department KPI navigation', () => {
  it('shows only the permitted management and review pages', () => {
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']);
    auth.hasRole.and.callFake(permission => permission === 'CAN_MANAGE_DEPARTMENT_KPI');
    const menu = new SideMenuComponent(jasmine.createSpyObj<Router>('router', ['navigate']), auth);
    const management = menu.navItems.find(item => item.key === 'NAV.KPI_MANAGEMENT')!;
    expect(menu.hasAccess(management)).toBeTrue();
    expect(management.children?.filter(item => menu.hasAccess(item)).map(item => item.route)).toEqual([
      '/kpi-management/department-kpis', '/kpi-management/kpi-results', '/kpi-management/kpi-review']);
    auth.hasRole.and.callFake(permission => permission === 'CAN_APPROVE_DEPARTMENT_KPI');
    expect(management.children?.filter(item => menu.hasAccess(item)).map(item => item.route)).toEqual(['/kpi-management/kpi-review']);
    const children = routes.find(route => route.path === '')?.children ?? [];
    expect(children.find(route => route.path === 'kpi-management/department-kpis')?.data?.['requiredRoles']).toEqual(['CAN_MANAGE_DEPARTMENT_KPI']);
    expect(children.find(route => route.path === 'kpi-management/kpi-review')?.data?.['requiredRoles']).toEqual([
      'CAN_APPROVE_DEPARTMENT_KPI', 'CAN_AUTHORIZE_INDIVIDUAL_KPI_ASSISTANCE', 'CAN_MANAGE_KPI_AMENDMENTS',
      'CAN_REVISE_COMPANY_KPI', 'CAN_PREPARE_DEPARTMENT_KPI_REVISION', 'CAN_MANAGE_DEPARTMENT_KPI', 'CAN_MANAGE_INDIVIDUAL_KPI_REVISIONS']);
    expect(children.some(route => route.path === 'kpi-management/team-reviews')).toBeFalse();
  });
  it('labels the separate Department pages in the top header', () => {
    const router = jasmine.createSpyObj<Router>('router', ['navigate'], { url: '/kpi-management/kpi-review', events: new Subject() });
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']); auth.hasRole.and.returnValue(false);
    const cycles = jasmine.createSpyObj<EvaluationCycleService>('cycles', ['getCurrentCycle']);
    const header = new AppTopHeaderComponent(router, auth); header.ngOnInit();
    expect(header.page).toEqual({ title: 'KPI_ASSISTANCE.REVIEW_TITLE', group: 'NAV.KPI_MANAGEMENT' });
    expect(cycles.getCurrentCycle).not.toHaveBeenCalled(); header.ngOnDestroy();
  });
});

describe('Central KPI result navigation', () => {
  it('lets a delegated result entrant reach KPI Results without plan-management pages', () => {
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']);
    auth.hasRole.and.callFake(permission => permission === 'CAN_ENTER_COMPANY_KPI_RESULTS');
    const menu = new SideMenuComponent(jasmine.createSpyObj<Router>('router', ['navigate']), auth);
    const management = menu.navItems.find(item => item.key === 'NAV.KPI_MANAGEMENT')!;
    expect(management.children?.filter(item => menu.hasAccess(item)).map(item => item.route))
      .toEqual(['/kpi-management/kpi-results']);
    const route = routes.find(item => item.path === '')?.children?.find(item => item.path === 'kpi-management/kpi-results');
    expect(route?.data?.['requiredRoles']).toContain('CAN_ENTER_COMPANY_KPI_RESULTS');
  });
});

describe('Individual KPI navigation', () => {
  it('lets an Individual revision initiator reach KPI Review without granting Superior responsibilities', () => {
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']);
    auth.hasRole.and.callFake(permission => permission === 'CAN_MANAGE_INDIVIDUAL_KPI_REVISIONS');
    const menu = new SideMenuComponent(jasmine.createSpyObj<Router>('router', ['navigate']), auth);
    const management = menu.navItems.find(item => item.key === 'NAV.KPI_MANAGEMENT')!;
    expect(menu.hasAccess(management)).toBeTrue();
    expect(management.children?.filter(item => menu.hasAccess(item)).map(item => item.route)).toEqual(['/kpi-management/kpi-review']);
    expect(menu.hasVisibleChildren(menu.navItems.find(item => item.key === 'NAV.TEAM_PERFORMANCE')!)).toBeFalse();
    expect(routes.find(route => route.path === '')?.children?.find(route => route.path === 'kpi-management/kpi-review')?.data?.['requiredRoles'])
      .toContain('CAN_MANAGE_INDIVIDUAL_KPI_REVISIONS');
  });
  it('exposes the existing KPI Review item to HR assistance permission without granting Team Reviews', () => {
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']); auth.hasRole.and.callFake(value => value === 'CAN_AUTHORIZE_INDIVIDUAL_KPI_ASSISTANCE');
    const menu = new SideMenuComponent(jasmine.createSpyObj<Router>('router', ['navigate']), auth);
    const management = menu.navItems.find(item => item.key === 'NAV.KPI_MANAGEMENT')!;
    expect(menu.hasVisibleChildren(management)).toBeTrue();
    expect(management.children?.filter(item => menu.hasAccess(item)).map(item => item.route)).toEqual(['/kpi-management/kpi-review']);
    expect(menu.hasVisibleChildren(menu.navItems.find(item => item.key === 'NAV.TEAM_PERFORMANCE')!)).toBeFalse();
  });
  it('uses separate employee and Superior permissions for the new page groups', () => {
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']);
    auth.hasRole.and.callFake(permission => permission === 'ROLE_USER');
    const menu = new SideMenuComponent(jasmine.createSpyObj<Router>('router', ['navigate']), auth);
    const personal = menu.navItems.find(item => item.key === 'NAV.MY_PERFORMANCE')!;
    const team = menu.navItems.find(item => item.key === 'NAV.TEAM_PERFORMANCE')!;
    const visibleRoutes = (group: typeof personal) => group.children?.filter(item => menu.hasAccess(item)).map(item => item.route);
    expect(menu.hasVisibleChildren(personal)).toBeTrue(); expect(menu.hasVisibleChildren(team)).toBeFalse();
    expect(visibleRoutes(personal)).toEqual(['/my-performance/dashboard', '/my-performance/my-kpi-plan', '/my-performance/my-assessments']);
    auth.hasRole.and.callFake(permission => permission === 'CAN_REVIEW_INDIVIDUAL_KPI');
    expect(menu.hasVisibleChildren(team)).toBeTrue(); expect(menu.hasVisibleChildren(personal)).toBeFalse();
    expect(visibleRoutes(team)).toEqual(['/team-performance/team-reviews']);
    auth.hasRole.and.callFake(permission => ['CAN_REVIEW_INDIVIDUAL_KPI', 'CAN_VIEW_TEAM_PERFORMANCE'].includes(permission));
    expect(visibleRoutes(team)).toEqual(['/team-performance/dashboard', '/team-performance/team-reviews']);
    const children = routes.find(route => route.path === '')?.children ?? [];
    expect(children.find(route => route.path === 'my-performance/my-kpi-plan')?.data?.['requiredRoles']).toEqual(['ROLE_USER']);
    expect(children.find(route => route.path === 'team-performance/team-reviews')?.data?.['requiredRoles']).toEqual(['CAN_REVIEW_INDIVIDUAL_KPI', 'CAN_REVIEW_KPI_ASSESSMENT', 'CAN_REVIEW_ATTITUDE_EVALUATION']);
    auth.hasRole.and.callFake(permission => permission === 'CAN_REVIEW_KPI_ASSESSMENT');
    expect(menu.hasVisibleChildren(team)).toBeTrue();
    auth.hasRole.and.callFake(permission => permission === 'CAN_REVIEW_ATTITUDE_EVALUATION');
    expect(menu.hasVisibleChildren(team)).toBeTrue();
    expect(menu.hasAccess(menu.navItems.find(item => item.key === 'NAV.KPI_ADMINISTRATION')!)).toBeFalse();
  });
  it('places each new page under its requested header group', () => {
    for (const [url, title, group] of [
      ['/my-performance/my-kpi-plan', 'INDIVIDUAL_KPI.TITLE', 'NAV.MY_PERFORMANCE'],
      ['/my-performance/my-assessments', 'MY_ASSESSMENTS.TITLE', 'NAV.MY_PERFORMANCE'],
      ['/team-performance/team-reviews', 'TEAM_REVIEWS.TITLE', 'NAV.TEAM_PERFORMANCE']
    ]) {
      const router = jasmine.createSpyObj<Router>('router', ['navigate'], { url, events: new Subject() });
      const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']); auth.hasRole.and.returnValue(false);
      const cycles = jasmine.createSpyObj<EvaluationCycleService>('cycles', ['getCurrentCycle']);
      const header = new AppTopHeaderComponent(router, auth); header.ngOnInit();
      expect(header.page).toEqual({ title, group }); expect(cycles.getCurrentCycle).not.toHaveBeenCalled(); header.ngOnDestroy();
    }
  });
});

describe('My Assessments navigation', () => {
  it('requires standard employee permission without annual administration or review privileges', () => {
    const children = routes.find(route => route.path === '')?.children ?? [];
    expect(children.find(route => route.path === 'my-performance/my-assessments')?.data?.['requiredRoles']).toEqual(['ROLE_USER']);
    const auth = jasmine.createSpyObj<AuthService>('auth', ['hasRole']); auth.hasRole.and.callFake(permission => permission === 'ROLE_USER');
    const menu = new SideMenuComponent(jasmine.createSpyObj<Router>('router', ['navigate']), auth);
    const personal = menu.navItems.find(item => item.key === 'NAV.MY_PERFORMANCE')!;
    expect(personal.children?.filter(item => menu.hasAccess(item)).map(item => item.route)).toContain('/my-performance/my-assessments');
  });
});
