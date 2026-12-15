import {
  afterNextRender,
  Component,
  computed,
  ElementRef,
  inject,
  Injector,
  input,
  model,
  output,
  viewChild,
} from '@angular/core';
import { CATALOG } from '../../core/catalog.generated';
import { Icon } from '../../shared/icon';
import { definitions, resourceFor, resourceIds, type MapId } from './infrastructure';
import { NetworkDiagram } from './network-diagram';
import type { PlanSummary } from './plan-summary';
import { ResourcePanel } from './resource-panel';

@Component({
  selector: 'iac-architecture-map',
  imports: [NetworkDiagram, ResourcePanel, Icon],
  templateUrl: './architecture-map.html',
  styleUrl: './architecture-map.scss',
})
export class ArchitectureMap {
  private readonly injector = inject(Injector);
  private readonly details = viewChild<ElementRef<HTMLElement>>('details');
  readonly api = input.required<string>();
  readonly db = input.required<string>();
  readonly port = input.required<string>();
  readonly sequence = input.required<number>();
  readonly loading = input.required<boolean>();
  readonly expanded = input(false);
  readonly selected = model<MapId | null>(null);
  readonly plan = input<PlanSummary | null>(null);
  readonly expand = output<void>();
  readonly explore = output<void>();
  protected readonly definitions = definitions;
  protected readonly resourceFor = resourceFor;
  protected readonly catalog = CATALOG;
  protected readonly count = resourceIds.length;
  protected readonly inventory = [
    { label: 'Contenedores', icon: 'box', type: 'docker_container' },
    { label: 'Redes', icon: 'network', type: 'docker_network' },
    { label: 'Volumen', icon: 'layers', type: 'docker_volume' },
    { label: 'Módulos', icon: 'folder', type: 'module' },
  ] as const;
  protected readonly counts = this.inventory.map((item) =>
    item.type === 'module'
      ? CATALOG.modules.length
      : resourceIds.filter((key) => CATALOG.resources[key].type === item.type).length,
  );
  protected readonly available = computed(() => this.api() === 'up' && this.db() === 'up');

  protected pick(key: MapId): void {
    this.selected.update((old) => (old === key ? null : key));
    if (this.selected()) {
      afterNextRender(() => this.details()?.nativeElement.scrollIntoView({ block: 'nearest' }), {
        injector: this.injector,
      });
    }
  }
}
