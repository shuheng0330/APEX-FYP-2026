import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { TranslateModule } from '@ngx-translate/core';

import { RolesCompetenciesTabComponent } from './roles-competencies-tab.component';

describe('RolesCompetenciesTabComponent', () => {
  let component: RolesCompetenciesTabComponent;
  let fixture: ComponentFixture<RolesCompetenciesTabComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [RolesCompetenciesTabComponent, TranslateModule.forRoot()],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideNoopAnimations()]
    })
      .compileComponents();

    fixture = TestBed.createComponent(RolesCompetenciesTabComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
