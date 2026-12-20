import { settings } from '$lib/settings/settings.svelte';
import {
  adding,
  deletedList,
  moving,
  newList,
  ratingOf,
  removing,
  savedList,
  toggledInList,
  withRating,
  withQueue,
  type PersonalData,
  type PersonalRating,
  type SeriesKey,
  type TopList,
} from './personal';

/** The reader's personal data in the settings (`personal`), with the writes the screens make. */
export const personal = {
  get data(): PersonalData {
    return settings.value.personal;
  },
  get queue() {
    return settings.value.personal.queue;
  },
  get lists() {
    return settings.value.personal.lists;
  },
  rating: (key: SeriesKey): PersonalRating => ratingOf(settings.value.personal, key),
  list: (id: string): TopList | undefined => settings.value.personal.lists.find((l) => l.id === id),
  isQueued: (key: SeriesKey) => settings.value.personal.queue.includes(key),
  setRating: (key: SeriesKey, rating: PersonalRating) => write(withRating(personal.data, key, rating)),
  toggleQueued: (key: SeriesKey) =>
    write(
      withQueue(
        personal.data,
        personal.isQueued(key) ? removing(personal.queue, key) : adding(personal.queue, key),
      ),
    ),
  removeFromQueue: (key: SeriesKey) => write(withQueue(personal.data, removing(personal.queue, key))),
  moveQueue: (from: number, to: number) => write(withQueue(personal.data, moving(personal.queue, from, to))),
  /** Chapters a day for a queued series (1 to 20); 0 clears it. */
  setDailyCount: (key: SeriesKey, count: number) => {
    const dailyCounts = { ...personal.data.dailyCounts };
    if (count < 1) delete dailyCounts[key];
    else dailyCounts[key] = Math.min(Math.trunc(count), 20);
    write({ ...personal.data, dailyCounts });
  },
  createList: (name: string, series: SeriesKey[] = []): TopList => {
    const list = newList(name, series);
    write(savedList(personal.data, list));
    return list;
  },
  saveList: (list: TopList) => write(savedList(personal.data, list)),
  deleteList: (id: string) => write(deletedList(personal.data, id)),
  moveList: (from: number, to: number) =>
    write({ ...personal.data, lists: moving(personal.lists, from, to) }),
  toggleInList: (listId: string, key: SeriesKey) => write(toggledInList(personal.data, listId, key)),
};

function write(next: PersonalData) {
  settings.set('personal', next);
}
