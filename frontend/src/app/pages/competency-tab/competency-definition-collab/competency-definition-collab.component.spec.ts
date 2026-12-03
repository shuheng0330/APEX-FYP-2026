import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { provideRouter } from '@angular/router';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { TranslateModule } from '@ngx-translate/core';

import { CompetencyDefinitionCollabComponent } from './competency-definition-collab.component';

describe('CompetencyDefinitionCollabComponent', () => {
  let component: CompetencyDefinitionCollabComponent;
  let fixture: ComponentFixture<CompetencyDefinitionCollabComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [CompetencyDefinitionCollabComponent, TranslateModule.forRoot()],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter([]), provideNoopAnimations()]
    })
    .compileComponents();

    fixture = TestBed.createComponent(CompetencyDefinitionCollabComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
