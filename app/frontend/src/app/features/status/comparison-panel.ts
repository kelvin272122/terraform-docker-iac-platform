import { Component, computed, inject, input } from '@angular/core';
import { toObservable, toSignal } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { map, of, startWith, switchMap } from 'rxjs';
import { DeploymentSession } from '../../core/deployment-session';
import { FRONTEND_VERSION } from '../../core/frontend-version.generated';
import type { ApiInfo } from '../../core/models/api-info.model';
import { LocalDateTimePipe } from '../../core/pipes/local-date-time.pipe';
import { Icon } from '../../shared/icon';
import { RecordsService } from '../records/records.service';

@Component({
  selector: 'iac-comparison-panel',
  imports: [Icon, RouterLink, LocalDateTimePipe],
  templateUrl: './comparison-panel.html',
  styleUrl: './comparison-panel.scss',
})
export class ComparisonPanel {
  readonly info = input.required<ApiInfo | null>();
  readonly checkedAt = input.required<string>();
  readonly stale = input.required<boolean>();
  readonly loading = input.required<boolean>();
  readonly persistence = input(false);
  protected readonly session = inject(DeploymentSession);
  private readonly records = inject(RecordsService);
  protected readonly data = computed(() => {
    const info = this.info();
    return info && this.session.for(info.environment);
  });
  protected readonly reference = computed(() => this.data()?.reference);
  protected readonly rows = computed(() => {
    const ref = this.reference();
    const info = this.stale() || this.loading() ? null : this.info();
    return [
      ['Instancia API', ref?.instanceId, info?.instanceId],
      ['Interfaz', ref?.frontend, FRONTEND_VERSION],
      ['Backend', ref?.appVersion, info?.appVersion],
      ['Contrato API', ref?.apiVersion, info?.apiVersion],
    ];
  });
  protected readonly witness = computed(
    () => (this.persistence() ? this.data()?.witness : this.reference()?.witness) ?? null,
  );
  private readonly query = computed(() => ({
    id: this.witness(),
    date: this.checkedAt(),
    unavailable: this.stale() || this.loading(),
  }));
  protected readonly verification = toSignal(
    toObservable(this.query).pipe(
      switchMap(({ id, unavailable }) => {
        if (!id || unavailable) return of('unknown');
        return this.records.list().pipe(
          map((result) =>
            !result.ok
              ? 'unknown'
              : result.value.items.some((record) => record.id === id)
                ? 'found'
                : 'missing',
          ),
          startWith('loading'),
        );
      }),
    ),
  );
}
