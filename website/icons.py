# SPDX-License-Identifier: MPL-2.0
PATHS={
'home':'M3 10 12 3l9 7v11h-6v-7H9v7H3z',
'start':'M14 4c3-2 6-2 8-2 0 4-1 7-4 10l-6 6-6-6zM7 11 2 10l4-4h5m2 11 1 5 4-4v-5M6 17l-3 4 4-2m8-11h1',
'calendar':'M3 6q0-2 2-2h14q2 0 2 2v13q0 2-2 2H5q-2 0-2-2zM3 10h18M8 2v4m8-4v4M8 14h1m3 0h1m3 0h1m-9 4h1m3 0h1',
'migration':'M4 13v6q0 2 2 2h12q2 0 2-2v-6M12 3v12m-5-5 5 5 5-5',
'sources':'M9 3a4 4 0 1 1 0 8 4 4 0 0 1 0-8ZM2 21v-2q0-5 7-5t7 5v2m1-17q6 4 0 7m2 4q3 1 3 6',
'meetings':'M2 7q0-2 2-2h9q2 0 2 2v10q0 2-2 2H4q-2 0-2-2zM15 10l7-4v12l-7-4',
'sync':'M3 10a9 9 0 0 1 15-5l3 3m0-5v5h-5m5 6a9 9 0 0 1-15 5l-3-3m0 5v-5h5',
'booking':'M12 2a10 10 0 1 0 .01 0M12 6v6l4 2',
'automation':'M14 2 4 14h7l-1 8 10-12h-7z',
'extensions':'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z',
'shortcuts':'M3 5h18q1 0 1 2v10q0 2-1 2H3q-1 0-1-2V7q0-2 1-2M6 9h.1m3.9 0h.1m3.9 0h.1m3.9 0h.1M6 12h.1m3.9 0h.1m3.9 0h.1m3.9 0h.1M9 15h6',
'privacy':'M12 2 3 6v5q1 8 9 11 8-3 9-11V6zM8 12l3 3 5-6',
'development':'m8 6-6 6 6 6m8-12 6 6-6 6M14 3l-4 18',
'performance':'M2 12h5l3-9 4 18 3-9h5',
'coverage':'M3 4h18v16H3zM3 10h18M3 15h18M10 4v16',
'plan':'M4 22V3h8l2 3h7v12h-8l-2-3H4',
'search':'M10.5 3a7.5 7.5 0 1 0 .01 0M16 16l5 5',
'locale':'M12 2a10 10 0 1 0 .01 0M2 12h20M12 2q-9 10 0 20 9-10 0-20',
'arrow':'M4 12h16m-7-7 7 7-7 7','back':'M20 12H4m7-7-7 7 7 7',
'down':'m6 9 6 6 6-6','menu':'M3 6h18M3 12h18M3 18h18',
'close':'m5 5 14 14M5 19 19 5','theme':'M21 14A9 9 0 0 1 10 3a9 9 0 1 0 11 11Z',
'out':'M6 18 18 6M6 6h12v12',
'github':'M9 21v-3c-3 1-4 0-5-2m11 5v-4q0-1-1-2c4-.5 7-2 7-7q0-2-2-3 .5-2 0-3-2 0-4 2-3-1-6 0Q7 2 5 2q-.5 1 0 3-2 1-2 3c0 5 3 6.5 7 7q-1 1-1 2',
}
def icon(name):
    return f'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="{PATHS[name]}"/></svg>'
