'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const jobs = require('./jobs.js');
const sync = require('./sync.js');

// Sunday 11 October 2026, 10:00 on the wall clock.
const at = (h, m, day) => Date.UTC(2026, 9, day || 11, h, m || 0);
const NOW = at(10, 0);
const TODAY = '2026-10-11';
const CATALOG = [
  { name: 'books', aliases: ['read', 'reading'], kind: 'app', target: 'com.apple.iBooksX' },
  { name: 'duolingo', aliases: ['duo'], kind: 'site', target: 'https://www.duolingo.com/learn' }
];
const CTX = { now: NOW, today: TODAY, fetched: true, catalog: CATALOG, bindings: {}, groups: [] };

/** A reminder as the app hands it over. */
const rem = (id, title, extra) => Object.assign({ id, title, done: false, completedAt: null, dueDay: null, dueMin: null }, extra || {});
/** What a reminder says, the way sync.js remembers it in reminderSeen. */
const seen = (r) => ({ title: r.title, dueDay: r.dueDay, dueMin: r.dueDay === null ? null : r.dueMin, done: r.done });

/** Today's jobs from typed text, with jobs linked to reminders that agree with them. */
function dayWith(text, links) {
  const day = jobs.newDay(TODAY);
  jobs.addJobs(day, jobs.parseJobs(text, NOW, CATALOG), NOW);
  for (const [jobID, r] of Object.entries(links || {})) {
    const j = day.jobs.find(x => x.id === jobID);
    j.reminderID = r.id;
    j.reminderSeen = seen(r);
  }
  return day;
}

/** Plays EventKit: carries out reminder operations on a list of reminders, and confirms each in the day. */
function apply(day, reminders, ops) {
  let list = reminders.map(r => Object.assign({}, r));
  let next = 100;
  const ids = [];
  for (const op of ops) {
    let id = null;
    if (op.op === 'create') {
      id = 'r' + next++;
      list.push(rem(id, op.title, { dueDay: op.dueDay, dueMin: op.dueMin }));
    } else if (op.op === 'update') {
      const r = list.find(x => x.id === op.reminderID);
      Object.assign(r, { title: op.title, dueDay: op.dueDay, dueMin: op.dueMin, done: op.done, completedAt: op.done ? NOW : null });
    } else {
      list = list.filter(x => x.id !== op.reminderID);
    }
    ids.push(id);
    sync.confirmReminder(day, op, id);
  }
  return { list, ids };
}

const ops = (result) => result.ops.map(o => [o.op, o.jobID, o.reminderID]);

// Every case is kept for the fixture: { name, kind, day, items, ctx, check(result) }.
const CASES = [];
function remindersCase(name, day, reminders, ctx, check) {
  CASES.push({ name, kind: 'reminders', day, items: reminders, ctx: Object.assign({}, CTX, ctx || {}), check });
}
function calendarCase(name, day, events, ctx, check) {
  CASES.push({ name, kind: 'calendar', day, items: events, ctx: Object.assign({ fetched: true }, ctx || {}), check });
}

// ---------------------------------------------------------------- pulling from Reminders ----

{
  const r1 = rem('r1', 'read'), r2 = rem('r2', 'call dad');
  const day = dayWith('read, call dad', { j1: r1, j2: r2 });
  day.jobs[0].eventID = 'e1';
  remindersCase('a failed fetch changes nothing', day, [], { fetched: false }, (res) => {
    assert.deepStrictEqual(res.day, day, 'not one job is touched');
    assert.deepStrictEqual(res.ops, []);
  });
  remindersCase('deleted in Reminders removes its live job', day, [r2], {}, (res) => {
    assert.deepStrictEqual(res.day.jobs.map(j => j.title), ['call dad']);
    assert.deepStrictEqual(res.day.droppedEvents, ['e1'], 'its calendar event goes too');
    assert.deepStrictEqual(res.ops, []);
  });
  remindersCase('a list emptied all at once deletes nothing', day, [], {}, (res) => {
    assert.deepStrictEqual(res.day.jobs.map(j => [j.title, j.reminderID]), [['read', null], ['call dad', null]]);
    assert.deepStrictEqual(ops(res), [['create', 'j1', null], ['create', 'j2', null]], 'made again in the list');
  });
}

{
  const r1 = rem('r1', 'read'), r2 = rem('r2', 'call dad');
  const day = dayWith('read, call dad', { j1: r1, j2: r2 });
  remindersCase('completed in Reminders ticks the job', day, [Object.assign({}, r1, { done: true, completedAt: at(9, 40) }), r2], {}, (res) => {
    assert.strictEqual(res.day.jobs[0].status, 'done');
    assert.strictEqual(res.day.jobs[0].doneAt, at(9, 40));
    assert.deepStrictEqual(res.ops, [], 'nothing to send back');
  });
  remindersCase('a title edited in Reminders renames the job', day, [Object.assign({}, r1, { title: 'read a chapter' }), r2], {}, (res) => {
    assert.strictEqual(res.day.jobs[0].title, 'read a chapter');
    assert.strictEqual(res.day.jobs[0].reminderSeen.title, 'read a chapter');
    assert.deepStrictEqual(res.ops, []);
  });
  remindersCase('a time set in Reminders today moves the job', day, [Object.assign({}, r1, { dueDay: TODAY, dueMin: 21 * 60 }), r2], {}, (res) => {
    assert.strictEqual(res.day.jobs[0].dueWall, at(21, 0));
    assert.deepStrictEqual(res.ops, []);
  });
  remindersCase('moved to another day in Reminders leaves today', day, [Object.assign({}, r1, { dueDay: '2026-10-13', dueMin: null }), r2], {}, (res) => {
    assert.deepStrictEqual(res.day.jobs.map(j => j.title), ['call dad']);
    assert.deepStrictEqual(res.ops, [], 'the reminder is left where he put it');
  });
}

{
  const r1 = rem('r1', 'read', { done: true, completedAt: at(9, 0) });
  const day = dayWith('read', {});
  jobs.finish(day, 'j1', at(9, 0));
  day.jobs[0].reminderID = 'r1';
  day.jobs[0].reminderSeen = seen(r1);
  remindersCase('unticked in Reminders after it was done reopens the job', day, [Object.assign({}, r1, { done: false, completedAt: null })], {}, (res) => {
    assert.strictEqual(res.day.jobs[0].status, 'open');
    assert.strictEqual(res.day.jobs[0].doneAt, null);
    assert.deepStrictEqual(res.ops, []);
  });
  remindersCase('a done job whose reminder is gone stays, unlinked', day, [rem('r2', 'other')], {}, (res) => {
    assert.deepStrictEqual(res.day.jobs.map(j => [j.title, j.status, j.reminderID]), [['read', 'done', null], ['other', 'open', 'r2']]);
  });
}

remindersCase('new reminders become jobs, read like typed ones', jobs.newDay(TODAY), [
  rem('r1', 'read 30 min by 10pm'),
  rem('r2', 'call dad', { dueDay: TODAY, dueMin: 18 * 60 }),
  rem('r3', 'milk, eggs', { dueDay: TODAY, dueMin: null }),
  rem('r4', 'dentist', { dueDay: '2026-10-12', dueMin: 9 * 60 }),
  rem('r5', 'watch the match', { dueDay: '2026-10-12', dueMin: 60 }),
  rem('r6', 'old thing', { done: true, completedAt: at(8, 0) }),
  rem('r7', '   ')
], {}, (res) => {
  assert.deepStrictEqual(res.day.jobs.map(j => [j.id, j.title, j.minutes, j.dueWall, j.starter, j.reminderID]), [
    ['j1', 'read', 30, at(22, 0), 'books', 'r1'],
    ['j2', 'call dad', null, at(18, 0), null, 'r2'],
    ['j3', 'milk, eggs', null, null, null, 'r3'],          // a comma in a reminder is part of its title
    ['j4', 'watch the match', null, at(1, 0, 12), null, 'r5']    // 01:00 tomorrow is still tonight's job day
  ]);
  // The dentist tomorrow, the finished one and the blank one are left alone.
  // "read 30 min by 10pm" is tidied in Reminders to what the job says: "read", at 22:00.
  assert.deepStrictEqual(res.ops, [{ op: 'update', jobID: 'j1', reminderID: 'r1', title: 'read', dueDay: TODAY, dueMin: 22 * 60, done: false, notes: null }]);
  assert.strictEqual(res.day.nextID, 5);
});

// ---------------------------------------------------------------- pushing to Reminders ----

{
  const r2 = rem('r2', 'call dad'), r3 = rem('r3', 'gym'), r4 = rem('r4', 'stretch');
  const day = dayWith('read 30 min by 10pm, call dad, gym, stretch, duolingo', { j2: r2, j3: r3, j4: r4 });
  jobs.finish(day, 'j2', at(9, 0));
  jobs.skip(day, 'j3');
  jobs.addJobs(day, jobs.parseJobs('stretch at 7pm', NOW, CATALOG), NOW);
  jobs.remove(day, 'j5');
  remindersCase('jobs go to Reminders: made, ticked, skipped, retimed', day, [r2, r3, r4], {}, (res) => {
    assert.deepStrictEqual(res.ops, [
      { op: 'create', jobID: 'j1', reminderID: null, title: 'read', dueDay: TODAY, dueMin: 22 * 60, done: false, notes: '30 min' },
      { op: 'update', jobID: 'j2', reminderID: 'r2', title: 'call dad', dueDay: null, dueMin: null, done: true, notes: null },
      { op: 'update', jobID: 'j3', reminderID: 'r3', title: 'gym', dueDay: null, dueMin: null, done: true, notes: 'skipped' },
      { op: 'update', jobID: 'j4', reminderID: 'r4', title: 'stretch', dueDay: TODAY, dueMin: 19 * 60, done: false, notes: null }
    ]);
  });
}

{
  const r1 = rem('r1', 'read'), r5 = rem('r5', 'gym');
  const day = dayWith('read, gym', { j1: r1, j2: r5 });
  jobs.remove(day, 'j2');
  assert.deepStrictEqual(day.droppedReminders, ['r5']);
  remindersCase('a job deleted here deletes its reminder, and it never comes back as a job', day, [r1, r5], {}, (res) => {
    assert.deepStrictEqual(ops(res), [['delete', null, 'r5']]);
    assert.deepStrictEqual(res.day.jobs.map(j => j.title), ['read']);
    assert.deepStrictEqual(res.day.droppedReminders, ['r5'], 'kept until the delete is confirmed');
  });
  remindersCase('a deletion already done in Reminders is forgotten', day, [r1], {}, (res) => {
    assert.deepStrictEqual(res.ops, []);
    assert.deepStrictEqual(res.day.droppedReminders, []);
  });
}

{
  // Made, then the app stopped before noting the new reminder's id.
  const day = dayWith('read', {});
  remindersCase('a reminder already made is taken, not made twice', day, [rem('r9', 'Read')], {}, (res) => {
    assert.deepStrictEqual(res.day.jobs.map(j => [j.title, j.reminderID]), [['Read', 'r9']]);
    assert.deepStrictEqual(ops(res), [], 'no second reminder, no second job');
  });
}

{
  // Reminders handed out a new identifier after a full iCloud sync.
  const r1 = rem('r1', 'read'), r2 = rem('r2', 'call dad');
  const day = dayWith('read, call dad', { j1: r1, j2: r2 });
  remindersCase('a new identifier for the same reminder keeps the job', day, [rem('r7', 'read'), r2], {}, (res) => {
    assert.deepStrictEqual(res.day.jobs.map(j => [j.title, j.reminderID]), [['read', 'r7'], ['call dad', 'r2']]);
    assert.deepStrictEqual(res.ops, []);
  });
}

{
  // Yesterday: "call dad" at 18:00, linked. Today it is carried, with a new id and no time.
  const r1 = rem('r1', 'call dad', { dueDay: '2026-10-10', dueMin: 18 * 60 });
  const yesterday = jobs.newDay('2026-10-10');
  jobs.addJobs(yesterday, jobs.parseJobs('stretch, call dad at 6pm', at(10, 0, 10), CATALOG), at(10, 0, 10));
  yesterday.jobs[1].reminderID = 'r1';
  yesterday.jobs[1].reminderSeen = seen(r1);
  yesterday.jobs[1].eventID = 'e1';
  const today = jobs.rollover(yesterday, TODAY);
  assert.deepStrictEqual(today.jobs.map(j => [j.id, j.title, j.reminderID, j.eventID]), [['j1', 'stretch', null, null], ['j2', 'call dad', 'r1', null]]);
  remindersCase('rollover keeps the link', today, [r1], {}, (res) => {
    assert.deepStrictEqual(res.day.jobs.map(j => [j.id, j.reminderID]), [['j1', null], ['j2', 'r1']], 'not deleted, not duplicated');
    assert.deepStrictEqual(res.ops, [
      { op: 'create', jobID: 'j1', reminderID: null, title: 'stretch', dueDay: null, dueMin: null, done: false, notes: null },
      // Its time from yesterday is gone here, so it goes in Reminders too.
      { op: 'update', jobID: 'j2', reminderID: 'r1', title: 'call dad', dueDay: null, dueMin: null, done: false, notes: null }
    ]);
  });
}

{
  // A reminder dated today with no time says what a job with no time says: left as it is.
  const r1 = rem('r1', 'read', { dueDay: TODAY, dueMin: null });
  remindersCase('a reminder dated today keeps its date', dayWith('read', { j1: r1 }), [r1], {}, (res) => {
    assert.deepStrictEqual(res.ops, []);
  });
}

// ---------------------------------------------------------------- the round trip ----

test('sync: no duplicate creates, and our own writes cause no more writes', () => {
  let day = dayWith('read 30 min, call dad at 6pm', {});
  let first = sync.syncReminders(day, [], CTX);
  assert.deepStrictEqual(ops(first), [['create', 'j1', null], ['create', 'j2', null]]);
  day = first.day;
  const { list } = apply(day, [], first.ops);
  assert.deepStrictEqual(day.jobs.map(j => j.reminderID), ['r100', 'r101']);
  // EventKit announces our own change; the next round finds nothing to do and makes no new job.
  const second = sync.syncReminders(day, list, CTX);
  assert.deepStrictEqual(second.ops, []);
  assert.deepStrictEqual(second.day, day);
  // Ticked here, then the round trip again.
  jobs.finish(day, 'j2', at(11, 0));
  const third = sync.syncReminders(day, list, CTX);
  assert.deepStrictEqual(ops(third), [['update', 'j2', 'r101']]);
  const after = apply(third.day, list, third.ops);
  assert.deepStrictEqual(sync.syncReminders(third.day, after.list, CTX).ops, []);
});

// ---------------------------------------------------------------- Calendar ----

{
  const day = dayWith('read 45 min by 10pm, call dad at 6pm, stretch, gym at 7pm, duolingo at 8pm', {});
  day.jobs[1].eventID = 'e2';      // call dad, already in the calendar at 18:00
  day.jobs[2].eventID = 'e3';      // stretch lost its time
  day.jobs[3].eventID = 'e4';      // gym, done: history
  jobs.finish(day, 'j4', NOW);
  day.jobs[3].dueWall = at(19, 30);
  day.jobs[4].eventID = 'e5';      // duolingo, renamed since
  day.jobs[4].title = 'duolingo spanish';
  day.droppedEvents = ['e9', 'e8'];
  const events = [
    { id: 'e2', title: 'call dad', startWall: at(18, 0), minutes: 30 },
    { id: 'e3', title: 'stretch', startWall: at(9, 0), minutes: 30 },
    { id: 'e4', title: 'gym', startWall: at(19, 0), minutes: 30 },
    { id: 'e5', title: 'duolingo', startWall: at(20, 0), minutes: 30 },
    { id: 'e9', title: 'deleted job', startWall: at(12, 0), minutes: 30 }
  ];
  calendarCase('timed jobs go to the calendar', day, events, {}, (res) => {
    assert.deepStrictEqual(res.ops, [
      { op: 'delete', jobID: null, eventID: 'e9', title: null, startWall: null, minutes: null },
      { op: 'create', jobID: 'j1', eventID: null, title: 'read', startWall: at(22, 0), minutes: 45 },
      { op: 'delete', jobID: 'j3', eventID: 'e3', title: null, startWall: null, minutes: null },
      { op: 'update', jobID: 'j5', eventID: 'e5', title: 'duolingo spanish', startWall: at(20, 0), minutes: 30 }
    ]);
    assert.deepStrictEqual(res.day.droppedEvents, ['e9'], 'e8 is already gone');
    const confirmed = JSON.parse(JSON.stringify(res.day));
    res.ops.forEach((op, i) => sync.confirmEvent(confirmed, op, op.op === 'create' ? 'e' + (20 + i) : null));
    assert.deepStrictEqual(confirmed.jobs.map(j => j.eventID), ['e21', 'e2', null, 'e4', 'e5']);
    assert.deepStrictEqual(confirmed.droppedEvents, []);
  });
  calendarCase('a failed calendar fetch changes nothing', day, [], { fetched: false }, (res) => {
    assert.deepStrictEqual(res.ops, []);
    assert.deepStrictEqual(res.day, day);
  });
}

{
  const day = dayWith('call dad at 6pm', {});
  calendarCase('an event already made is taken, not made twice', day, [{ id: 'e7', title: 'call dad', startWall: at(18, 0), minutes: 30 }], {}, (res) => {
    assert.strictEqual(res.day.jobs[0].eventID, 'e7');
    assert.deepStrictEqual(res.ops, []);
  });
}

// ---------------------------------------------------------------- Notes ----

const NOTES_CASES = [];
{
  const day = jobs.newDay(TODAY);
  jobs.addJobs(day, jobs.parseJobs('work: email the landlord by 12, read 30 min, work: standup, gym', NOW, CATALOG, {}, ['work', 'home']), NOW);
  jobs.finish(day, 'j3', NOW);
  jobs.skip(day, 'j4');
  jobs.start(day, 'j2', NOW);
  NOTES_CASES.push({ day, groups: ['work', 'home'] }, { day, groups: [] }, { day: jobs.newDay('2026-12-15'), groups: [] });
}

test('sync: the day\'s note in Apple Notes', () => {
  assert.strictEqual(sync.notesTitle('2026-12-15'), 'Jobs · Tuesday 15 December');
  assert.strictEqual(sync.notesTitle(TODAY), 'Jobs · Sunday 11 October');
  assert.deepStrictEqual(sync.notesPage(NOTES_CASES[0].day, NOTES_CASES[0].groups), {
    title: 'Jobs · Sunday 11 October',
    lines: [
      { kind: 'heading', text: 'work' },
      { kind: 'job', text: '☐ email the landlord · by 12:00' },
      { kind: 'job', text: '☑ standup' },
      { kind: 'heading', text: 'other' },
      { kind: 'job', text: '☐ read · on it · 30 min' },
      { kind: 'job', text: '☐ gym · skipped' }
    ]
  });
  assert.deepStrictEqual(sync.notesPage(NOTES_CASES[1].day, []).lines.map(l => l.kind), ['job', 'job', 'job', 'job'], 'no folders: no headings');
  assert.deepStrictEqual(sync.notesPage(NOTES_CASES[2].day, []), { title: 'Jobs · Tuesday 15 December', lines: [{ kind: 'empty', text: 'No jobs yet.' }] });
});

// ---------------------------------------------------------------- running the cases ----

const run = (c) => c.kind === 'reminders' ? sync.syncReminders(c.day, c.items, c.ctx) : sync.syncCalendar(c.day, c.items, c.ctx);

for (const c of CASES) {
  test('sync: ' + c.name, () => {
    const before = JSON.stringify(c.day);
    c.check(run(c));
    assert.strictEqual(JSON.stringify(c.day), before, 'the day handed in is never changed');
  });
}

test('write sync fixtures', () => {
  const out = CASES.map((c) => {
    const result = run(c);
    // Confirm every operation the way the app does, creates getting made-up ids, to check confirm too.
    const confirmed = JSON.parse(JSON.stringify(result.day));
    const confirms = result.ops.map((op, i) => ({ index: i, id: op.op === 'create' ? 'new' + i : null }));
    confirms.forEach(({ index, id }) => (c.kind === 'reminders' ? sync.confirmReminder : sync.confirmEvent)(confirmed, result.ops[index], id));
    return { name: c.name, kind: c.kind, day: c.day, items: c.items,
      ctx: { now: c.ctx.now || null, today: c.ctx.today || null, fetched: c.ctx.fetched, groups: c.ctx.groups || [], bindings: c.ctx.bindings || {} },
      result, confirms, confirmed };
  });
  fs.writeFileSync(path.join(__dirname, '..', 'fixtures', 'sync.json'), JSON.stringify({
    catalog: CATALOG,
    cases: out,
    notes: NOTES_CASES.map(n => ({ day: n.day, groups: n.groups, page: sync.notesPage(n.day, n.groups) })),
    titles: ['2026-12-15', TODAY, '2027-01-01', '2028-02-29'].map(key => ({ key, title: sync.notesTitle(key) }))
  }, null, 2));
});
