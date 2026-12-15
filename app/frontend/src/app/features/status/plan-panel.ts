import { Component, computed, inject, input, signal, type SimpleChanges } from '@angular/core';
import { FormControl, FormGroup, ReactiveFormsModule } from '@angular/forms';
import { takeUntilDestroyed, toSignal } from '@angular/core/rxjs-interop';
import { CATALOG } from '../../core/catalog.generated';
import type { Environment } from '../../core/deployment-session';
import { LocalDateTimePipe } from '../../core/pipes/local-date-time.pipe';
import { Icon } from '../../shared/icon';
import { actionLabels, parsePlan, PlanStore } from './plan-summary';

@Component({
  selector: 'iac-plan-panel',
  imports: [ReactiveFormsModule, LocalDateTimePipe, Icon],
  templateUrl: './plan-panel.html',
  styleUrl: './plan-panel.scss',
})
export class PlanPanel {
  readonly environment = input.required<Environment | null>();
  readonly suggestPort = input(false);
  protected readonly store = inject(PlanStore);
  protected readonly labels = actionLabels;
  protected readonly ports = CATALOG.ports;
  protected readonly port = new FormControl('', { nonNullable: true });
  protected readonly summary = new FormControl('', { nonNullable: true });
  protected readonly form = new FormGroup({ summary: this.summary });
  protected readonly fallback = new FormControl<Environment>(this.store.fallback(), {
    nonNullable: true,
  });
  protected readonly target = computed(() => this.environment() ?? this.store.fallback());
  private readonly proposed = toSignal(this.port.valueChanges, { initialValue: '' });
  protected readonly error = signal('');
  protected readonly copyMessage = signal('');
  protected readonly isReplacement = (change: { action: string }) => change.action === 'replace';
  protected readonly command = computed(() => {
    const port = this.proposed();
    if (port && (!/^[1-9]\d{3,4}$/.test(port) || Number(port) < 1024 || Number(port) > 65535))
      return '';
    return `bash infra/scripts/plan.sh ${this.target()}${port ? ' --port ' + port : ''} --panel`;
  });
  protected readonly otherPort = computed(() => {
    const plan = this.store.imported();
    return (
      plan &&
      (plan.port !== this.ports[this.target()] ||
        String(plan.proposedPort ?? '') !== this.proposed())
    );
  });

  constructor() {
    this.fallback.valueChanges.pipe(takeUntilDestroyed()).subscribe((env) => {
      this.store.fallback.set(env);
      this.copyMessage.set('');
    });
  }

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['suggestPort']) this.port.setValue(this.suggestPort() ? '8090' : '');
    this.copyMessage.set('');
  }

  protected async copy(): Promise<void> {
    try {
      await navigator.clipboard.writeText(this.command());
      this.copyMessage.set('Comando copiado.');
    } catch {
      this.copyMessage.set('Selecciona el comando para copiarlo manualmente.');
    }
  }

  protected import(): void {
    const plan = parsePlan(this.summary.value);
    this.summary.reset();
    this.error.set('');
    this.store.imported.set(null);
    if (!plan) {
      this.error.set('Resumen no válido. Copia únicamente el JSON que genera plan.sh con --panel.');
    } else if (plan.environment !== this.target()) {
      this.error.set(`El plan es de ${plan.environment}. Se esperaba el entorno ${this.target()}.`);
    } else {
      this.store.imported.set(plan);
    }
  }
}
