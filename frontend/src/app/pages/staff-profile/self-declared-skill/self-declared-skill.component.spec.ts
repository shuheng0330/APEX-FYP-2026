import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideRouter } from '@angular/router';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { TranslateModule } from '@ngx-translate/core';

import { SelfDeclaredSkillComponent } from './self-declared-skill.component';

describe('SelfDeclaredSkillComponent', () => {
  let component: SelfDeclaredSkillComponent;
  let fixture: ComponentFixture<SelfDeclaredSkillComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [SelfDeclaredSkillComponent, TranslateModule.forRoot()],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter([]), provideNoopAnimations()]
    })
    .compileComponents();

    fixture = TestBed.createComponent(SelfDeclaredSkillComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
