export const SYNC_INTERVALS=[15,30,60,120,300,900];
export function interval(value){return SYNC_INTERVALS.includes(value)?value:30;}
export function intervalLabel(value){const n=interval(value);return n<60?'Co '+n+' s':'Co '+n/60+' min';}
export function shouldPoll({connected,busy,automatic,force,localChange,immediate,now,lastAttempt,retry,seconds}){
  if(!connected||busy)return false;
  if(force)return true;
  if(!automatic||now<retry)return false;
  if(localChange&&immediate)return true;
  return !lastAttempt||now<lastAttempt||now-lastAttempt>=interval(seconds)*1000;
}
export const WIDGETS={agenda:'Najbliższe terminy',tasks:'Zadania',shift:'Grafik pracy',shopping:'Lista zakupów',budget:'Budżet',reminders:'Przypomnienia',today:'Podsumowanie dnia'};
export function selectWidgets(value){return Array.isArray(value)?Object.keys(WIDGETS).filter(k=>value.includes(k)):Object.keys(WIDGETS);}
