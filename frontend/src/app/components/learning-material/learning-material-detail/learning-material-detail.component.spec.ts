import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { LearningMaterial } from '../../../models/learning-material.model';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';

import { LearningMaterialDetailComponent } from './learning-material-detail.component';

describe('LearningMaterialDetailComponent', () => {
  let component: LearningMaterialDetailComponent;
  let fixture: ComponentFixture<LearningMaterialDetailComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [LearningMaterialDetailComponent],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideNoopAnimations()]
    })
    .compileComponents();

    fixture = TestBed.createComponent(LearningMaterialDetailComponent);
    component = fixture.componentInstance;
    const material: LearningMaterial = {
      materialId: 1,
      title: 'Test course',
      description: 'Example learning material',
      departments: [],
      competency: [],
      materialType: [],
      createdBy: 'test',
      createdAt: '2026-01-01',
      updatedBy: 'test',
      updatedAt: '2026-01-01'
    };
    fixture.componentRef.setInput('selectedMaterial', material);
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
