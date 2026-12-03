import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting } from '@angular/common/http/testing';
import { TranslateModule } from '@ngx-translate/core';

import { EditCompetencyAssignmentCollabComponent } from './edit-competency-assignment-collab.component';

describe('EditCompetencyAssignmentCollabComponent', () => {
  let component: EditCompetencyAssignmentCollabComponent;
  let fixture: ComponentFixture<EditCompetencyAssignmentCollabComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [EditCompetencyAssignmentCollabComponent, TranslateModule.forRoot()],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideNoopAnimations()]
    })
    .compileComponents();

    fixture = TestBed.createComponent(EditCompetencyAssignmentCollabComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
