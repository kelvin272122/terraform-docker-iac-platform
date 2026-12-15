import { NgTemplateOutlet } from '@angular/common';
import {
  afterNextRender,
  Component,
  computed,
  ElementRef,
  inject,
  signal,
  viewChild,
} from '@angular/core';
import { takeUntilDestroyed, toSignal } from '@angular/core/rxjs-interop';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { Subject, finalize, startWith, switchMap } from 'rxjs';

import { FRONTEND_VERSION } from '../../core/frontend-version.generated';
import type { ApiHealth } from '../../core/models/api-health.model';
import type { ApiInfo } from '../../core/models/api-info.model';
import { LocalDateTimePipe } from '../../core/pipes/local-date-time.pipe';
import { StatusService, type StatusSnapshot } from './status.service';
import { CATALOG } from '../../core/catalog.generated';
import { Icon } from '../../shared/icon';
import { ArchitectureMap } from './architecture-map';
import { ComparisonPanel } from './comparison-panel';
import { resourceFor, type MapId } from './infrastructure';
import { PlanPanel } from './plan-panel';
import { PlanStore } from './plan-summary';
import { ResourcePanel } from './resource-panel';
import { steps, views, type View } from './presentation';

export type ApiAvailability = 'checking' | 'up' | 'partial' | 'down' | 'unexpected';
export type DatabaseState = 'unknown' | 'up' | 'down' | 'checking';

@Component({
  selector: 'app-status-page',
  imports: [
    RouterLink,
    NgTemplateOutlet,
    Icon,
    LocalDateTimePipe,
    ArchitectureMap,
    ResourcePanel,
    PlanPanel,
    ComparisonPanel,
  ],
  templateUrl: './status-page.html',
  styleUrl: './status-page.scss',
})
export class StatusPage {
  private readonly statusService = inject(StatusService);
  private readonly refreshTrigger = new Subject<void>();
  private readonly router = inject(Router);
  private readonly fragment = toSignal(inject(ActivatedRoute).fragment);
  private readonly stage = viewChild.required<ElementRef<HTMLDialogElement>>('stage');
  private readonly store = inject(PlanStore);
  private started = 0;
  protected readonly views = views;
  protected readonly steps = steps;
  protected readonly sequence = signal(0);
  protected readonly duration = signal<number | null>(null);
  protected readonly completedAt = signal('');
  protected readonly selected = signal<MapId | null>(null);
  protected readonly resource = computed(() => resourceFor(this.selected() ?? 'web') ?? 'web');
  protected readonly step = signal<number | null>(null);
  protected readonly presenting = signal(false);
  protected readonly activeStep = computed(() =>
    this.step() === null ? null : steps[this.step()!],
  );
  protected readonly view = computed<View>(() => {
    if (this.presenting()) return this.activeStep()?.view ?? '';
    return views.find((item) => item.id === this.fragment())?.id ?? '';
  });
  protected readonly plan = computed(() => {
    const plan = this.store.imported();
    const env = this.infoStale() ? null : this.info()?.environment;
    return plan?.environment === (env ?? this.store.fallback()) ? plan : null;
  });
  protected readonly showPlan = computed(
    () =>
      this.view() === 'plan' ||
      (this.presenting() && this.step() === null && this.fragment() === 'plan'),
  );
  protected readonly port = computed(() => {
    const info = this.info();
    return info && !this.infoStale() ? String(CATALOG.ports[info.environment]) : 'HTTP';
  });
  protected readonly fullscreen = !!document.fullscreenEnabled;
  protected readonly fullscreenError = signal(false);
  private enteredFullscreen = false;
  protected readonly recovered = signal(false);

  protected readonly frontendVersion = FRONTEND_VERSION;
  protected readonly loading = signal(false);
  protected readonly apiState = signal<ApiAvailability>('checking');
  protected readonly databaseState = signal<DatabaseState>('checking');
  protected readonly info = signal<ApiInfo | null>(null);
  protected readonly infoStale = signal(false);
  protected readonly infoError = signal<string | null>(null);
  protected readonly healthError = signal<string | null>(null);
  protected readonly lastHealthCheckAt = signal<string | null>(null);
  protected readonly lastHealthyAt = signal<string | null>(null);
  protected readonly healthStale = signal(false);

  constructor() {
    afterNextRender(() => {
      if (this.fragment() === 'persistencia') {
        this.present(steps.findIndex((step) => step.exercise === 'persistence'));
        void this.router.navigate(['/estado'], { replaceUrl: true });
      }
    });
    this.refreshTrigger
      .pipe(
        startWith(undefined),
        switchMap(() => {
          this.loading.set(true);
          this.sequence.update((value) => value + 1);
          this.started = performance.now();
          return this.statusService.load().pipe(finalize(() => this.loading.set(false)));
        }),
        takeUntilDestroyed(),
      )
      .subscribe((snapshot) => this.applySnapshot(snapshot));
  }

  protected present(index: number | null): void {
    const selection = this.selected();
    this.presenting.set(true);
    this.goTo(index);
    if (index === null) this.selected.set(selection);
    this.stage().nativeElement.showModal();
  }

  protected goTo(index: number | null): void {
    if (index !== null && (index < 0 || index >= steps.length)) return;
    this.step.set(index);
    this.selected.set(index === null ? null : (steps[index].selected ?? null));
    this.stage().nativeElement.scrollTop = 0;
  }

  protected finish(): void {
    if (this.enteredFullscreen && document.fullscreenElement) void document.exitFullscreen();
    this.enteredFullscreen = false;
    this.fullscreenError.set(false);
    this.presenting.set(false);
    this.step.set(null);
    this.selected.set(null);
  }

  ngOnDestroy(): void {
    if (this.enteredFullscreen && document.fullscreenElement) void document.exitFullscreen();
  }

  protected keyboard(event: KeyboardEvent): void {
    if (
      this.step() === null ||
      event.altKey ||
      event.metaKey ||
      event.ctrlKey ||
      (event.target as HTMLElement).closest('input, textarea, select, dialog dialog, [role=region]')
    )
      return;
    if (event.key === 'ArrowRight' || event.key === 'ArrowLeft') {
      event.preventDefault();
      this.goTo(this.step()! + (event.key === 'ArrowRight' ? 1 : -1));
    }
  }

  protected async toggleFullscreen(): Promise<void> {
    try {
      if (document.fullscreenElement) await document.exitFullscreen();
      else {
        await document.documentElement.requestFullscreen();
        this.enteredFullscreen = true;
      }
    } catch {
      this.fullscreenError.set(true);
    }
  }

  protected explore(): void {
    if (this.presenting()) this.goTo(steps.findIndex((step) => step.view === 'recursos'));
    else void this.router.navigate(['/estado'], { fragment: 'recursos' });
  }

  protected refresh(): void {
    if (this.loading()) {
      return;
    }

    this.refreshTrigger.next();
  }

  protected apiLabel(): string {
    switch (this.apiState()) {
      case 'up':
        return 'Disponible';
      case 'partial':
        return 'Disponible parcialmente';
      case 'down':
        return 'No disponible';
      case 'unexpected':
        return 'Respuesta no válida';
      case 'checking':
        return 'Comprobando…';
    }
  }

  protected databaseLabel(): string {
    switch (this.databaseState()) {
      case 'up':
        return 'Disponible';
      case 'down':
        return 'No disponible';
      case 'unknown':
        return 'Desconocida';
      case 'checking':
        return 'Comprobando…';
    }
  }

  protected apiClass(): string {
    return this.stateClass(this.apiState());
  }

  protected databaseClass(): string {
    return this.stateClass(this.databaseState());
  }

  protected hasStaleData(): boolean {
    return this.infoStale() || this.healthStale();
  }

  protected liveSummary(): string {
    return `API: ${this.apiLabel()}. PostgreSQL: ${this.databaseLabel()}.`;
  }

  private applySnapshot(snapshot: StatusSnapshot): void {
    const infoResult = snapshot.info;
    const healthResult = snapshot.health;
    this.completedAt.set(new Date().toISOString());
    this.duration.set(
      infoResult.ok && healthResult.ok ? Math.round(performance.now() - this.started) : null,
    );
    this.recovered.set(
      this.databaseState() !== 'checking' &&
        this.databaseState() !== 'up' &&
        healthResult.ok &&
        healthResult.value.database === 'up',
    );

    if (infoResult.ok) {
      if (this.info() && this.info()?.environment !== infoResult.value.environment) {
        this.lastHealthCheckAt.set(null);
        this.lastHealthyAt.set(null);
        this.recovered.set(false);
      }
      this.info.set(infoResult.value);
      this.infoStale.set(false);
      this.infoError.set(null);
    } else {
      this.infoError.set(infoResult.failure.message);
      if (this.info() !== null) {
        this.infoStale.set(true);
      }
    }

    if (healthResult.ok) {
      this.applyHealth(healthResult.value);
    } else {
      this.databaseState.set('unknown');
      this.healthError.set(healthResult.failure.message);
      this.healthStale.set(this.lastHealthCheckAt() !== null);
      this.apiState.set(
        infoResult.ok
          ? 'partial'
          : healthResult.failure.kind === 'network' ||
              healthResult.failure.kind === 'timeout' ||
              (healthResult.failure.kind === 'http' &&
                [502, 504].includes(healthResult.failure.status ?? 0))
            ? 'down'
            : 'unexpected',
      );
    }
  }

  private applyHealth(health: ApiHealth): void {
    this.lastHealthCheckAt.set(health.checkedAt);
    this.healthError.set(null);
    this.healthStale.set(false);
    this.apiState.set('up');

    if (health.database === 'up') {
      this.databaseState.set('up');
      this.lastHealthyAt.set(health.checkedAt);
    } else {
      this.databaseState.set('down');
    }
  }

  private stateClass(state: ApiAvailability | DatabaseState): string {
    switch (state) {
      case 'up':
        return 'status-value--ok';
      case 'down':
        return 'status-value--error';
      case 'partial':
      case 'unexpected':
      case 'unknown':
        return 'status-value--warning';
      case 'checking':
        return 'status-value--pending';
    }
  }
}
