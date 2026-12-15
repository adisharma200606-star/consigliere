/*
 * Consigliere jobs sync: the day's jobs kept in step with Apple Reminders (both ways), a calendar (one way)
 * and a note in Apple Notes (one way). Pure logic: the app fetches, calls these, and carries out the
 * operations they return with EventKit and AppleScript. The Swift package ports this file (JobSync.swift).
 *
 * Times follow jobs.js: "wall-clock milliseconds", what the clock on the wall says written as if it were UTC.
 * A reminder's date arrives as plain words the app read off it: dueDay "2026-10-11" and dueMin, minutes past
 * midnight (null for a date with no time).
 *
 * How the two sides agree. Each linked job keeps `reminderSeen`: what its reminder said the last time both
 * sides agreed. On every sync:
 *   - a field where the reminder differs from reminderSeen was changed in Reminders: the job takes it;
 *   - otherwise, a field where the job differs from what the reminder says was changed here: an "update"
 *     operation sends it to Reminders.
 * This is the same idea as a three-way merge in git, with reminderSeen as the common ancestor. It needs no
 * clocks, so a Mac and an iPhone whose clocks disagree cannot confuse it.
 */
(function (root) {
  'use strict';

  var core = typeof require === 'function' ? require('./core.js') : root.ConsigliereCore;
  var jobs = typeof require === 'function' ? require('./jobs.js') : root.ConsigliereJobs;

  var MIN = 60000, DAY = 86400000;
  var WEEKDAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  var MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October',
    'November', 'December'];
  /** How long a calendar event lasts when the job has no length. */
  var DEFAULT_EVENT_MINUTES = 30;

  function clone(v) { return JSON.parse(JSON.stringify(v)); }
  function two(n) { return (n < 10 ? '0' : '') + n; }
  function isLive(j) { return j.status === 'open' || j.status === 'started'; }

  /** "2026-10-11" at midnight, as a wall time. */
  function dayStartWall(key) {
    var p = String(key).split('-');
    return Date.UTC(parseInt(p[0], 10), parseInt(p[1], 10) - 1, parseInt(p[2], 10));
  }
  /** The calendar date of a wall time: "2026-10-12" for 00:30 on the 12th, even though its job day is the 11th. */
  function dateOfWall(wall) {
    var d = new Date(wall);
    return d.getUTCFullYear() + '-' + two(d.getUTCMonth() + 1) + '-' + two(d.getUTCDate());
  }
  function minutesOfWall(wall) { return Math.floor((((wall % DAY) + DAY) % DAY) / MIN); }

  // ------------------------------------------------------------ Reminders ----

  /** The few things a reminder and a job share. A time without a date means nothing, so it is dropped. */
  function stateOf(r) {
    var dueDay = r.dueDay || null;
    return { title: r.title || '', dueDay: dueDay, dueMin: dueDay === null || r.dueMin === undefined ? null : r.dueMin,
      done: !!r.done };
  }

  function sameState(a, b) {
    return a.title === b.title && a.dueDay === b.dueDay && a.dueMin === b.dueMin && a.done === b.done;
  }

  /** Is this date today's job day? A time counts by the 04:00 rule (00:30 on the 12th is still the 11th);
   *  a date with no time counts only when it is today's date. */
  function dueIsToday(state, today) {
    if (state.dueDay === null) return false;
    if (state.dueMin === null) return state.dueDay === today;
    return jobs.dayKey(dayStartWall(state.dueDay) + state.dueMin * MIN) === today;
  }

  function dueWallOf(state) {
    return state.dueDay !== null && state.dueMin !== null ? dayStartWall(state.dueDay) + state.dueMin * MIN : null;
  }

  /**
   * What the job wants its reminder to say. A job that is done or skipped only asks for the tick: its title
   * and date stay as the reminder has them (it is history). A job with no time keeps a reminder dated today
   * with no time as it is, since that says the same thing; otherwise it asks for no date at all.
   */
  function wanted(job, seen, today) {
    if (!isLive(job)) return { title: job.title, dueDay: seen.dueDay, dueMin: seen.dueMin, done: true };
    if (job.dueWall === null) {
      var keepDate = seen !== null && seen.dueMin === null && seen.dueDay === today;
      return { title: job.title, dueDay: keepDate ? today : null, dueMin: null, done: false };
    }
    return { title: job.title, dueDay: dateOfWall(job.dueWall), dueMin: minutesOfWall(job.dueWall), done: false };
  }

  function reminderOp(op, jobID, reminderID, state, notes) {
    return { op: op, jobID: jobID, reminderID: reminderID,
      title: state ? state.title : null, dueDay: state ? state.dueDay : null, dueMin: state ? state.dueMin : null,
      done: state ? state.done : null, notes: notes };
  }

  /**
   * One round of keeping the jobs and a Reminders list in step.
   *
   * day:       today's job day (not changed; a new one is returned)
   * reminders: every reminder in the list, as [{ id, title, done, completedAt, dueDay, dueMin }]. The app
   *            fetches the unfinished ones and the ones finished in the last few days.
   * ctx:       { now, today, fetched, catalog, bindings, groups }
   *            fetched: the app has access, the list exists, and the fetch came back. When it is false nothing
   *            at all happens, because an empty answer from a failed fetch would look like "every reminder was
   *            deleted" and delete every job.
   *
   * Returns { day, ops }. Each op is { op: 'create' | 'update' | 'delete', jobID, reminderID, title, dueDay,
   * dueMin, done, notes }. After carrying one out, the app calls confirmReminder so the job remembers it.
   */
  function syncReminders(day, reminders, ctx) {
    var out = clone(day);
    out.droppedReminders = out.droppedReminders || [];
    out.droppedEvents = out.droppedEvents || [];
    if (!ctx.fetched) return { day: out, ops: [] };
    var today = ctx.today, now = ctx.now;

    var byID = {};
    reminders.forEach(function (r) { byID[r.id] = r; });
    // A reminder is "claimed" once a job owns it, so no two jobs share one and no claimed one becomes a new job.
    var claimed = {};
    // A reminder whose job was deleted here is on its way out: never relinked, never turned back into a job.
    out.droppedReminders.forEach(function (id) { claimed[id] = true; });
    var linked = out.jobs.filter(function (j) { return j.reminderID !== null; });
    var found = linked.filter(function (j) { return byID[j.reminderID]; });
    found.forEach(function (j) { claimed[j.reminderID] = true; });
    // Every linked reminder gone at once looks like a list that was emptied, replaced or reset (or a sync that
    // lost its identifiers), not like someone deleting reminders one by one. Then no job is deleted.
    var listLooksReset = linked.length >= 2 && found.length === 0;

    var sameTitle = function (title, test) {
      var key = core.normalize(title);
      return reminders.filter(function (r) { return !claimed[r.id] && core.normalize(r.title || '') === key && test(r); })[0] || null;
    };

    // 1. Jobs whose reminder is missing from the list.
    var kept = [];
    out.jobs.forEach(function (job) {
      if (job.reminderID !== null && !byID[job.reminderID]) {
        // Reminders sometimes hands out new identifiers after a full iCloud sync. The same title, in the same
        // state, unclaimed, is the same reminder under a new name.
        var twin = sameTitle(job.title, function (r) { return !!r.done === !isLive(job); });
        if (twin) {
          job.reminderID = twin.id;
          claimed[twin.id] = true;
        } else if (isLive(job) && !listLooksReset) {
          // Deleted in Reminders: gone from the list here too. Its calendar event goes with it.
          if (job.eventID) out.droppedEvents.push(job.eventID);
          return;
        } else {
          // Finished jobs are history and stay; after a reset, the live ones are made again below.
          job.reminderID = null;
          job.reminderSeen = null;
        }
      }
      kept.push(job);
    });
    out.jobs = kept;

    // 2. Linked jobs take what was changed in Reminders.
    out.jobs = out.jobs.filter(function (job) {
      if (job.reminderID === null) return true;
      var r = byID[job.reminderID];
      var now_ = stateOf(r);
      var seen = job.reminderSeen || now_;
      job.reminderSeen = now_;
      if (now_.title !== seen.title && now_.title.trim() !== '') job.title = now_.title;
      if (now_.done !== seen.done) {
        if (now_.done && isLive(job)) {
          job.status = 'done';
          job.doneAt = r.completedAt === null || r.completedAt === undefined ? now : r.completedAt;
          job.ignored = 0; job.snoozedUntil = null;
        } else if (!now_.done && !isLive(job)) {
          // Unticked in Reminders after it was ticked here: back on the list.
          job.status = 'open'; job.doneAt = null; job.startedAt = null;
          job.ignored = 0; job.snoozedUntil = null;
        }
      }
      if ((now_.dueDay !== seen.dueDay || now_.dueMin !== seen.dueMin) && isLive(job)) {
        if (now_.dueDay === null || dueIsToday(now_, today)) {
          job.dueWall = dueWallOf(now_);
        } else {
          // Moved to another day in Reminders: it leaves today's list, and comes back as a new job on that day.
          if (job.eventID) out.droppedEvents.push(job.eventID);
          return false;
        }
      }
      return true;
    });

    // 3. Jobs with no reminder take an unclaimed one with the same title, due today or undated, instead of
    //    making a second one. This is what stops duplicates after a crash between "made it" and "noted its id".
    out.jobs.forEach(function (job) {
      if (job.reminderID !== null || !isLive(job)) return;
      var twin = sameTitle(job.title, function (r) { var s = stateOf(r); return !s.done && (s.dueDay === null || dueIsToday(s, today)); });
      if (!twin) return;
      job.reminderID = twin.id;
      job.reminderSeen = stateOf(twin);
      claimed[twin.id] = true;
      // The two are the same job: his spelling in Reminders stays ("Read" is not renamed "read"), and a time
      // the reminder has fills a job that has none.
      job.title = twin.title;
      if (job.dueWall === null) job.dueWall = dueWallOf(job.reminderSeen);
    });

    // 4. New reminders, unfinished and due today or undated, become jobs. The title goes through the same
    //    reading as typed jobs, so "read 30 min by 10pm" is read 30 minutes, by 22:00.
    reminders.forEach(function (r) {
      var state = stateOf(r);
      if (claimed[r.id] || state.done) return;
      if (state.dueDay !== null && !dueIsToday(state, today)) return;   // another day: left alone
      var drafts = jobs.parseJobs(state.title, now, ctx.catalog || [], ctx.bindings || {}, ctx.groups || []);
      // A comma in a reminder is part of its title ("milk, eggs"), not two jobs.
      var title = state.title.trim();
      var draft = drafts.length === 1 ? drafts[0]
        : { title: title, minutes: null, dueWall: null, starter: jobs.bindStarter(title, ctx.catalog || [], ctx.bindings || {}), group: null };
      if (!draft.title) return;
      var own = dueWallOf(state);
      if (own !== null) draft.dueWall = own;
      var job = jobs.newJob('j' + out.nextID, draft, now);
      out.nextID += 1;
      job.reminderID = r.id;
      job.reminderSeen = state;
      out.jobs.push(job);
      claimed[r.id] = true;
    });

    // 5. What goes to Reminders.
    var ops = [];
    out.droppedReminders.forEach(function (id) { if (byID[id]) ops.push(reminderOp('delete', null, id, null, null)); });
    // One already gone from Reminders needs nothing more.
    out.droppedReminders = out.droppedReminders.filter(function (id) { return byID[id]; });
    out.jobs.forEach(function (job) {
      if (job.reminderID === null) {
        if (isLive(job)) ops.push(reminderOp('create', job.id, null, wanted(job, null, today), job.minutes !== null ? job.minutes + ' min' : null));
        return;
      }
      var want = wanted(job, job.reminderSeen, today);
      if (sameState(want, job.reminderSeen)) return;
      var notes = job.status === 'skipped' && !job.reminderSeen.done ? 'skipped' : null;
      ops.push(reminderOp('update', job.id, job.reminderID, want, notes));
    });
    return { day: out, ops: ops };
  }

  /**
   * An operation was carried out. `id` is the new reminder's identifier for a create (null if it failed).
   * Changes `day` in place, like the functions in jobs.js. Only now does the job remember the reminder: if
   * the app failed half way, the next sync simply tries again.
   */
  function confirmReminder(day, op, id) {
    var job = op.jobID ? day.jobs.filter(function (j) { return j.id === op.jobID; })[0] : null;
    var state = { title: op.title, dueDay: op.dueDay, dueMin: op.dueMin, done: op.done };
    if (op.op === 'create' && job && id) {
      job.reminderID = id;
      job.reminderSeen = state;
    } else if (op.op === 'update' && job && job.reminderID === op.reminderID) {
      job.reminderSeen = state;
    } else if (op.op === 'delete') {
      day.droppedReminders = (day.droppedReminders || []).filter(function (x) { return x !== op.reminderID; });
    }
    return day;
  }

  // ------------------------------------------------------------ Calendar ----

  function eventOp(op, jobID, eventID, want) {
    return { op: op, jobID: jobID, eventID: eventID, title: want ? want.title : null,
      startWall: want ? want.startWall : null, minutes: want ? want.minutes : null };
  }

  /**
   * One way: jobs with a time get an event at that time in the chosen calendar.
   * events: the events the app could find, [{ id, title, startWall, minutes }]: every job's own event by its
   *         identifier, plus the calendar's events from today on (to spot one already made).
   * ctx:    { fetched }
   * Returns { day, ops }; ops are { op, jobID, eventID, title, startWall, minutes }.
   *   - a live job with a time: create, or update when the title, time or length changed;
   *   - a live job that lost its time, or a job deleted here: delete;
   *   - a done or skipped job: its event is left alone, as history.
   */
  function syncCalendar(day, events, ctx) {
    var out = clone(day);
    out.droppedEvents = out.droppedEvents || [];
    if (!ctx.fetched) return { day: out, ops: [] };
    var byID = {}, claimed = {};
    events.forEach(function (e) { byID[e.id] = e; });
    out.droppedEvents.forEach(function (id) { claimed[id] = true; });
    out.jobs.forEach(function (j) { if (j.eventID && byID[j.eventID]) claimed[j.eventID] = true; });

    var ops = [];
    out.droppedEvents.forEach(function (id) { if (byID[id]) ops.push(eventOp('delete', null, id, null)); });
    out.droppedEvents = out.droppedEvents.filter(function (id) { return byID[id]; });

    out.jobs.forEach(function (job) {
      var ev = job.eventID ? byID[job.eventID] || null : null;
      // Gone from the calendar (deleted there, or moved off): forget it; a timed job gets a new one below.
      if (job.eventID && !ev) job.eventID = null;
      if (!isLive(job)) return;
      if (job.dueWall === null) {
        if (ev) ops.push(eventOp('delete', job.id, ev.id, null));
        return;
      }
      var want = { title: job.title, startWall: job.dueWall, minutes: job.minutes || DEFAULT_EVENT_MINUTES };
      if (!ev) {
        // Already made, but its id was never noted (the app stopped half way): take it instead of a second one.
        ev = events.filter(function (e) { return !claimed[e.id] && e.title === want.title && e.startWall === want.startWall; })[0] || null;
        if (ev) { job.eventID = ev.id; claimed[ev.id] = true; }
      }
      if (!ev) ops.push(eventOp('create', job.id, null, want));
      else if (ev.title !== want.title || ev.startWall !== want.startWall || ev.minutes !== want.minutes) ops.push(eventOp('update', job.id, ev.id, want));
    });
    return { day: out, ops: ops };
  }

  /** An event operation was carried out; `id` is the new event's identifier for a create. Changes `day`. */
  function confirmEvent(day, op, id) {
    var job = op.jobID ? day.jobs.filter(function (j) { return j.id === op.jobID; })[0] : null;
    if (op.op === 'create' && job && id) job.eventID = id;
    if (op.op === 'delete') {
      if (job && job.eventID === op.eventID) job.eventID = null;
      day.droppedEvents = (day.droppedEvents || []).filter(function (x) { return x !== op.eventID; });
    }
    return day;
  }

  // ------------------------------------------------------------ Notes ----

  /** "Jobs · Tuesday 15 December", from the job day's key. */
  function notesTitle(key) {
    var d = new Date(dayStartWall(key));
    return 'Jobs · ' + WEEKDAYS[d.getUTCDay()] + ' ' + d.getUTCDate() + ' ' + MONTHS[d.getUTCMonth()];
  }

  /**
   * The day's note: { title, lines }, each line { kind: 'heading' | 'job' | 'empty', text }. One way, rewritten
   * whole on every change. Ticked jobs show ☑, the rest ☐, with folder headings when folders are set up.
   */
  function notesPage(day, groups) {
    groups = groups || [];
    var lines = [];
    if (!day.jobs.length) lines.push({ kind: 'empty', text: 'No jobs yet.' });
    jobs.sections(day, groups, 0).forEach(function (section) {
      if (groups.length) lines.push({ kind: 'heading', text: section.group || 'other' });
      section.ids.forEach(function (id) {
        var j = day.jobs.filter(function (x) { return x.id === id; })[0];
        var parts = [];
        if (j.status === 'skipped') parts.push('skipped');
        else if (j.status === 'started') parts.push('on it');
        if (j.dueWall !== null) parts.push('by ' + two(Math.floor(minutesOfWall(j.dueWall) / 60)) + ':' + two(minutesOfWall(j.dueWall) % 60));
        if (j.minutes !== null) parts.push(j.minutes + ' min');
        var mark = j.status === 'done' ? '☑' : '☐';
        lines.push({ kind: 'job', text: mark + ' ' + j.title + (parts.length ? ' · ' + parts.join(' · ') : '') });
      });
    });
    return { title: notesTitle(day.day), lines: lines };
  }

  var api = {
    DEFAULT_EVENT_MINUTES: DEFAULT_EVENT_MINUTES,
    syncReminders: syncReminders, confirmReminder: confirmReminder,
    syncCalendar: syncCalendar, confirmEvent: confirmEvent,
    notesTitle: notesTitle, notesPage: notesPage,
    dateOfWall: dateOfWall, dayStartWall: dayStartWall
  };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.ConsigliereSync = api;
})(typeof self !== 'undefined' ? self : this);
