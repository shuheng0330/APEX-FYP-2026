import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideRouter } from '@angular/router';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { TranslateModule } from '@ngx-translate/core';

import { CareerPathwayTabComponent } from './career-pathway-tab.component';

describe('CareerPathwayPageComponent', () => {
  let component: CareerPathwayTabComponent;
  let fixture: ComponentFixture<CareerPathwayTabComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [CareerPathwayTabComponent, TranslateModule.forRoot()],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter([]), provideNoopAnimations()]
    })
    .compileComponents();

    fixture = TestBed.createComponent(CareerPathwayTabComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
