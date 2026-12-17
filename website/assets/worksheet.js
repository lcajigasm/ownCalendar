// SPDX-License-Identifier: MPL-2.0
'use strict';
(() => {
  const panel = document.querySelector('#worksheet');
  const dialog = panel.querySelector('dialog');
  const form = panel.querySelector('form');
  if (!dialog.showModal) return;
  const inputs = form.elements;
  const count = panel.querySelector('#run-count');
  const download = panel.querySelector('#export-runs');
  const upload = panel.querySelector('#run-file');
  const error = panel.querySelector('#run-error');
  const cases = new Map();
  const records = new Map();
  const key = record => record.id + ':' + record.network;
  let active;
  let changed = false;
  window.addEventListener('beforeunload',event => {
    if (!changed) return;
    event.preventDefault();
    event.returnValue = true;
  });
  const fields = ['version','plan','steps','errors','outcome','issue','status'];
  function load() {
    const saved = records.get(key({id:active.id,network:inputs.network.value}));
    for (const name of fields) inputs[name].value = saved?.[name] ?? '';
  }
  for (const row of document.querySelectorAll('table.recordable tbody tr')) {
    const cells = [...row.cells].map(cell => cell.textContent.trim());
    const id = cells[0];
    const chapter = cells.length === 5;
    const product = chapter ? (id.startsWith('B') ? 'BusyCal' : 'Fantastical') : cells[1];
    const surface = cells[chapter ? 1 : 3];
    const steps = chapter ? cells[2] : cells[4];
    const expected = chapter ? '' : cells[5];
    const link = row.querySelector('a').href;
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'log-test';
    button.setAttribute('aria-haspopup','dialog');
    const entry = {id,product,surface,steps,expected,link,button};
    button.onclick = () => {
      active = entry;
      form.reset();
      if (records.has(id+':online') && !records.has(id+':offline')) inputs.network.value = 'offline';
      load();
      panel.querySelector('#test-heading').textContent = product + ' · ' + id;
      panel.querySelector('#test-instructions').textContent = [surface,steps,expected].filter(Boolean).join(' · ');
      dialog.showModal();
    };
    cases.set(id,entry);
    row.cells[0].append(button);
  }
  function refresh() {
    count.textContent = count.dataset.label + ' · ' + records.size + ' / ' + cases.size * 2;
    download.disabled = records.size === 0;
    for (const [id,entry] of cases) {
      const n = Number(records.has(id+':online')) + Number(records.has(id+':offline'));
      entry.button.textContent = dialog.dataset.record + (n ? ' ('+n+'/2)' : '');
      entry.button.setAttribute('aria-label',entry.button.textContent + ' · ' + id);
    }
  }
  function valid(r) {
    const keys = ['id','product','link','surface','scenario','expected','date','network',...fields];
    return r && Object.keys(r).every(k => keys.includes(k))
      && ['surface','scenario','expected'].every(k => typeof r[k] === 'string' && r[k].length <= 1000)
      && cases.has(r.id) && cases.get(r.id).product === r.product && cases.get(r.id).link === r.link
      && ['online','offline'].includes(r.network) && ['pass','fail','blocked'].includes(r.status)
      && ['steps','errors'].every(k => Number.isInteger(r[k]) && r[k]>=0 && r[k]<=99999)
      && ['version','plan','outcome','issue'].every(k =>
        typeof r[k]==='string' && r[k].length<=inputs[k].maxLength && (k==='issue' || r[k].trim()))
      && typeof r.date==='string' && !Number.isNaN(Date.parse(r.date));
  }
  inputs.network.onchange = load;
  panel.querySelector('#cancel-test').onclick = () => dialog.close();
  form.onsubmit = e => {
    e.preventDefault();
    const record = {id:active.id, product:active.product, link:active.link,
      surface:active.surface, scenario:active.steps, expected:active.expected,
      date:new Date().toISOString(), ...Object.fromEntries(new FormData(form))};
    record.steps = Number(record.steps);
    record.errors = Number(record.errors);
    if (!valid(record)) { inputs.outcome.focus(); return; }
    records.set(key(record),record);
    changed = true;
    refresh();
    dialog.close();
  };
  download.onclick = () => {
    const json = JSON.stringify({schema:1,records:[...records.values()]},null,2);
    const anchor = document.createElement('a');
    anchor.href = URL.createObjectURL(new Blob([json],{type:'application/json'}));
    anchor.download = 'ownCalendar-tests.json';
    anchor.click();
    changed = false;
    setTimeout(() => URL.revokeObjectURL(anchor.href),1000);
  };
  panel.querySelector('#import-runs').onclick = () => upload.click();
  upload.onchange = async () => {
    const file = upload.files[0];
    upload.value = '';
    if (!file) return;
    error.hidden = true;
    try {
      if (file.size > 2000000) throw Error();
      const log = JSON.parse(await file.text());
      if (log.schema!==1 || !Array.isArray(log.records) || log.records.length>2*cases.size) throw Error();
      const additions = new Map();
      for (const r of log.records) {
        if (!valid(r) || additions.has(key(r))) throw Error();
        const prior = records.get(key(r));
        if (prior && JSON.stringify(prior)!==JSON.stringify(r)) throw Error();
        additions.set(key(r),r);
      }
      for (const [k,v] of additions) records.set(k,v);
      refresh();
    } catch { error.hidden = false; }
  };
  panel.hidden = false;
  refresh();
})();
