import { Component, input } from '@angular/core';

const paths = {
  grid: 'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
  database:
    'M3 6a9 3.5 0 1 0 18 0 9 3.5 0 1 0-18 0 M3 6v12c0 4.7 18 4.7 18 0V6 M3 12c0 4.7 18 4.7 18 0',
  code: 'm7 7-5 5 5 5m10-10 5 5-5 5M14 4l-4 16',
  plan: 'M5 3h9l5 5v13H5z M14 3v6h5M9 13h6m-6 4h4',
  compare: 'M3 7h17l-4-4m5 14H4l4 4 M20 7l-4 4M4 17l4-4',
  play: 'M6 4.5v15L19 12z',
  refresh: 'M20 5v5h-5m5 0A8 8 0 1 0 19 16',
  menu: 'M3 6h18M3 12h18M3 18h18',
  arrow: 'M4 12h16m-6-6 6 6-6 6',
  back: 'M20 12H4m6-6-6 6 6 6',
  expand: 'M4 9V4h5m6 0h5v5m0 6v5h-5m-6 0H4v-5',
  close: 'M6 6l12 12M6 18 18 6',
  time: 'M3 12a9 9 0 1 0 18 0 9 9 0 1 0-18 0 M12 7v5l3 2',
  pulse: 'M2 12h5l3-9 4 18 3-9h5',
  check: 'm4 12 5 5L20 6',
  server: 'M3 4h18v6H3z M3 14h18v6H3z M7 7h.5M7 17h.5',
  box: 'm12 2 9 5v10l-9 5-9-5V7zM3 7l9 5 9-5M12 12v10M8 5l9 5',
  network: 'M9 3h6v5H9zM3 16h6v5H3zM15 16h6v5h-6zM12 8v4m-6 4v-4h12v4',
  lock: 'M5 10h14v11H5z M8 10V7a4 4 0 1 1 8 0v3m-4 4v3',
  pin: 'M8 3h8l-1 7 4 4v1H5v-1l4-4zM12 15v7',
  copy: 'M9 8h11v13H9zM15 5V3H4v13h2',
  home: 'M4 5h16v13H4zM9 21h6M12 18v3M7 9l2 2-2 2m5 0h4',
  plus: 'M5 12h14M12 5v14',
  trash: 'M3 6h18M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7M14 10v7',
  eye: 'M2 12q10-16 20 0-10 16-20 0m7 0a3 3 0 1 0 6 0 3 3 0 1 0-6 0',
  folder: 'M3 6h7l2 2h9v12H3zM3 11h18',
  layers: 'm2 7 10-5 10 5-10 5zm0 5 10 5 10-5M2 17l10 5 10-5',
  info: 'M3 12a9 9 0 1 0 18 0 9 9 0 1 0-18 0 M12 11v6m0-10v.4',
  warning: 'M12 3 2 21h20z M12 10v4m0 3v.1',
  terraform: 'M3 2l5 3v6L3 8zm7 4 5 3v6l-5-3zm0 8 5 3v5l-5-3zm7-5 5-3v6l-5 3z',
  docker:
    'M2 11h15c2 0 3-2 3-3l2 3-2 1c-1 5-5 8-10 8s-8-4-8-9zm2-3h1m3 0h1m3 0h1m3 0h1M8 5h1m3 0h1m-1-3h1',
} as const;
export type IconName = keyof typeof paths;

@Component({
  selector: 'iac-icon',
  host: { 'aria-hidden': 'true' },
  template: `<svg
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    stroke-width="1.8"
    stroke-linecap="round"
    stroke-linejoin="round"
    focusable="false"
  >
    <path [attr.d]="paths[name()]" [attr.fill]="name() === 'terraform' ? 'currentColor' : 'none'" />
  </svg>`,
  styles: `
    :host {
      display: inline-flex;
      width: 1.2em;
      height: 1.2em;
      flex: none;
      vertical-align: middle;
    }
    svg {
      width: 100%;
      height: 100%;
    }
  `,
})
export class Icon {
  readonly name = input.required<IconName>();
  protected readonly paths = paths;
}
