// Foreground and surface colors shared by the warm light palettes.
export const ON_ACTION = '#FFFDF8';
export const CLAY_ACTION = '#8C452D';
export const GREEN_ACTION = '#4C633E';
export const FIELD_HINT = '#6C5544';
export const SLIDER_TRACK = '#977A63';

export const SUMMARY_DARK = '#81442B';
export const SUMMARY_MID = '#8C4F32';
export const SUMMARY_LIGHT = '#925539';
export const SUMMARY_COPY = '#FFF3DF';
export const SUMMARY_AMOUNT = '#FFF8EB';

export const ROOM_LABEL = '#FFF5E4';
export const ROOM_LABEL_ACTIVE = '#FFF1CA';
export const ROOM_LABEL_QUIET = '#F5E4CE';
export const ROOM_LABEL_INK = '#523524';
export const ROOM_LABEL_EDGE = '#85583D';

export const CHART_SURFACE = '#FFFBF2';
export const FLOW_SURFACE = '#FFFDF6';
export const FLOW_INCOME = '#476642';
export const FLOW_GAP = '#9A4539';
export const FLOW_QUIET = '#795E4B';
export const REPLAY_BAR = '#86573C';
export const REPLAY_UPCOMING = '#79634F';
export const FORECAST_TRACK = '#E9DCC8';
export const JAR_EMPTY = '#FFFDF4';
export const JAR_USED = '#A96936';
export const JAR_OVER = '#A44C3D';

export function chartCategoryColor(id: string): string {
  switch (id) {
    case 'food': return '#A74F34';
    case 'drink': return '#895639';
    case 'study': return '#4C735D';
    case 'digital': return '#4C678D';
    case 'clothing': return '#76587D';
    case 'daily': return '#80712F';
    case 'transport': return '#3D727D';
    case 'entertainment': return '#9C4D60';
    case 'sports': return '#596A3D';
    default: return '#586879';
  }
}
