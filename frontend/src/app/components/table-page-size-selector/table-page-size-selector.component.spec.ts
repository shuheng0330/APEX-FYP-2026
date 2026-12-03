import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideNoopAnimations } from '@angular/platform-browser/animations';
import { TranslateModule } from '@ngx-translate/core';

import { TablePageSizeSelectorComponent } from './table-page-size-selector.component';

describe('TablePageSizeSelectorComponent', () => {
  let component: TablePageSizeSelectorComponent;
  let fixture: ComponentFixture<TablePageSizeSelectorComponent>;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [TablePageSizeSelectorComponent, TranslateModule.forRoot()],
      providers: [provideNoopAnimations()]
    })
    .compileComponents();

    fixture = TestBed.createComponent(TablePageSizeSelectorComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });
});
