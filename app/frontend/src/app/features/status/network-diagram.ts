import { Component, computed, input, output, type SimpleChanges } from '@angular/core';
import { CATALOG } from '../../core/catalog.generated';
import { Icon } from '../../shared/icon';
import { definitions, related, type MapId, type ResourceId } from './infrastructure';
import { MapNode } from './map-node';
import { actionLabels, type PlanSummary } from './plan-summary';

@Component({
  selector: 'iac-network-diagram',
  imports: [Icon, MapNode],
  templateUrl: './network-diagram.html',
  styleUrl: './network-diagram.scss',
})
export class NetworkDiagram {
  readonly api = input.required<string>();
  readonly db = input.required<string>();
  readonly port = input.required<string>();
  readonly selected = input.required<MapId | null>();
  readonly sequence = input.required<number>();
  readonly loading = input.required<boolean>();
  readonly plan = input<PlanSummary | null>(null);
  readonly select = output<MapId>();
  protected animate = false;
  protected readonly definitions = definitions;
  protected readonly visible = computed(() => {
    const selected = this.selected();
    return related(selected === 'terraform' ? 'docker' : selected);
  });
  protected readonly networks = ['frontend', 'backend'] as const;
  protected readonly nodes = ['browser', 'web', 'api', 'postgres', 'data'] as const;
  protected readonly connections = computed(
    () =>
      [
        {
          from: 'browser',
          label: this.port() === 'HTTP' ? 'HTTP' : `:${this.port()}`,
          state: 'route',
        },
        { from: 'web', label: ':3000', state: this.api() },
        { from: 'api', label: ':5432', state: this.db() },
        { from: 'postgres', label: 'Montaje', state: 'mount' },
      ] as const,
  );

  ngOnChanges(changes: SimpleChanges): void {
    // Cambiar de vista no equivale a realizar una consulta.
    if (changes['sequence']) this.animate = this.loading() || !changes['sequence'].firstChange;
  }

  protected action(id: ResourceId | 'browser'): string {
    if (id === 'browser') return '';
    const action = this.plan()?.resources.find(
      (r) => r.address === CATALOG.resources[id].address,
    )?.action;
    return action ? actionLabels[action] : '';
  }
}
