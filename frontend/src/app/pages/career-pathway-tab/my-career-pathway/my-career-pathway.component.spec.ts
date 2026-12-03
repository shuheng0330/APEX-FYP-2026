import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { TranslateModule } from '@ngx-translate/core';
import { provideRouter } from '@angular/router';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';

import { MyCareerPathwayComponent } from './my-career-pathway.component';

describe('MyCareerPathwayComponent', () => {
  let component: MyCareerPathwayComponent;
  let fixture: ComponentFixture<MyCareerPathwayComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [MyCareerPathwayComponent, TranslateModule.forRoot()],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter([]), provideNoopAnimations()]
    })
    .compileComponents();

    fixture = TestBed.createComponent(MyCareerPathwayComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
