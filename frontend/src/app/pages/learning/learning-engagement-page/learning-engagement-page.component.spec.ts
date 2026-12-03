import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { TranslateModule } from '@ngx-translate/core';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';

import { LearningEngagementPageComponent } from './learning-engagement-page.component';

describe('LearningEngagementPageComponent', () => {
  let component: LearningEngagementPageComponent;
  let fixture: ComponentFixture<LearningEngagementPageComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [LearningEngagementPageComponent, TranslateModule.forRoot()],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideNoopAnimations()]
    })
    .compileComponents();

    fixture = TestBed.createComponent(LearningEngagementPageComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
