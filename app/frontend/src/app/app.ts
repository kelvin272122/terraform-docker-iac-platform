import { Component, inject, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { BreakpointObserver } from '@angular/cdk/layout';
import { NavigationEnd, Router, RouterLink, RouterOutlet } from '@angular/router';
import { MatButtonModule } from '@angular/material/button';
import { MatSidenavModule } from '@angular/material/sidenav';
import { filter } from 'rxjs';
import { Icon } from './shared/icon';
import { FRONTEND_VERSION } from './core/frontend-version.generated';

const DESKTOP_QUERY = '(min-width: 960px)';

@Component({
  selector: 'app-root',
  imports: [RouterOutlet, RouterLink, Icon, MatButtonModule, MatSidenavModule],
  templateUrl: './app.html',
  styleUrl: './app.scss',
})
export class App {
  private readonly breakpointObserver = inject(BreakpointObserver);
  private readonly router = inject(Router);

  protected readonly isDesktop = signal(this.breakpointObserver.isMatched(DESKTOP_QUERY));
  protected readonly mobileMenuOpen = signal(false);
  protected readonly version = FRONTEND_VERSION;
  protected readonly current = signal(this.router.url);
  protected readonly sections = [
    {
      label: 'Laboratorio',
      items: [
        { path: '/estado', fragment: '', icon: 'grid', name: 'Estado' },
        { path: '/registros', fragment: '', icon: 'database', name: 'Registros' },
      ],
    },
    {
      label: 'Terraform',
      items: [
        { path: '/estado', fragment: 'recursos', icon: 'code', name: 'Recursos HCL' },
        { path: '/estado', fragment: 'plan', icon: 'plan', name: 'Plan de cambios' },
        { path: '/estado', fragment: 'comparar', icon: 'compare', name: 'Comparar' },
      ],
    },
  ] as const;

  constructor() {
    this.breakpointObserver
      .observe(DESKTOP_QUERY)
      .pipe(takeUntilDestroyed())
      .subscribe(({ matches }) => {
        this.isDesktop.set(matches);
        if (matches) {
          this.mobileMenuOpen.set(false);
        }
      });

    this.router.events
      .pipe(
        filter((event): event is NavigationEnd => event instanceof NavigationEnd),
        takeUntilDestroyed(),
      )
      .subscribe((event) => {
        this.current.set(event.urlAfterRedirects);
        this.mobileMenuOpen.set(false);
      });
  }

  protected toggleMobileMenu(): void {
    this.mobileMenuOpen.update((open) => !open);
  }

  protected closeMobileMenu(): void {
    this.mobileMenuOpen.set(false);
  }
}
