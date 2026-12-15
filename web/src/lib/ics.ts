// Rappel de révision : événement quotidien avec alerte, à ajouter au Calendrier de l'iPhone.
// (Les applications web ne peuvent pas programmer de notifications locales sans serveur.)
export function reminderIcs(hour: number, minute: number): Blob {
  const pad = (n: number) => String(n).padStart(2, '0');
  const d = new Date();
  d.setDate(d.getDate() + (d.getHours() * 60 + d.getMinutes() >= hour * 60 + minute ? 1 : 0));
  const date = `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}`;
  const stamp = new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d+Z$/, 'Z');
  const ics = [
    'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//SDIS Pocket//FR', 'CALSCALE:GREGORIAN', 'METHOD:PUBLISH',
    'BEGIN:VEVENT', `UID:sdis-pocket-revision-${Date.now()}@sdis-pocket`, `DTSTAMP:${stamp}`,
    `DTSTART:${date}T${pad(hour)}${pad(minute)}00`, `DTEND:${date}T${pad(hour)}${pad((minute + 15) % 60)}00`,
    'RRULE:FREQ=DAILY', 'SUMMARY:Révision SDIS Pocket 🚒', 'DESCRIPTION:Quelques minutes de flashcards ou de QCM.',
    'BEGIN:VALARM', 'ACTION:DISPLAY', 'DESCRIPTION:Révision SDIS Pocket', 'TRIGGER:PT0M', 'END:VALARM',
    'END:VEVENT', 'END:VCALENDAR'
  ].join('\r\n');
  return new Blob([ics], { type: 'text/calendar' });
}
