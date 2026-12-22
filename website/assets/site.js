// SPDX-License-Identifier: MPL-2.0
'use strict';
const $ = selector => document.querySelector(selector);
const root = document.documentElement;
const dialog = $('#finder');
const input = $('#query');
const results = $('#results');
const menu = $('#menu');
const sidebar = $('#sidebar');
let theme;
try { theme = localStorage.getItem('ownTheme'); } catch {}
root.dataset.theme = theme || (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light');
$('#theme').onclick = () => {
  root.dataset.theme = root.dataset.theme === 'dark' ? 'light' : 'dark';
  try { localStorage.setItem('ownTheme', root.dataset.theme); } catch {}
};
$('#lang').onchange = e => {
  const page = location.pathname.split('/').pop() || 'index.html';
  location.assign('../' + e.target.value + '/' + page + location.hash);
};
function showMenu(open) {
  sidebar.classList.toggle('open',open);
  menu.setAttribute('aria-expanded',String(open));
}
menu.onclick = () => showMenu(!sidebar.classList.contains('open'));
document.addEventListener('click', e => {
  if (!menu.contains(e.target) && !sidebar.contains(e.target)) showMenu(false);
});
const active = $('#sidebar a[aria-current]');
if (active.offsetTop + active.offsetHeight > sidebar.offsetHeight) sidebar.scrollTop = active.offsetTop - 130;
const headings = [...document.querySelectorAll('article h2')];
function highlight() {
  const current = headings.filter(el => el.getBoundingClientRect().top <= 130).pop() || headings[0];
  document.querySelectorAll('aside a').forEach(el => el.classList.toggle('active',el.hash === '#' + current.id));
}
if (headings.length) {
  highlight();
  addEventListener('scroll',highlight,{passive:true});
}
document.querySelectorAll('pre').forEach(pre => {
  const copy = document.createElement('button');
  copy.textContent = document.body.dataset.copy;
  copy.onclick = async () => {
    const code = pre.querySelector('code');
    try {
      await navigator.clipboard.writeText(code.textContent.trimEnd());
      copy.textContent = document.body.dataset.copied;
      setTimeout(() => copy.textContent = document.body.dataset.copy,1800);
    } catch { getSelection().selectAllChildren(code); }
  };
  pre.prepend(copy);
});
let index = window.offlineIndex;
const normalize = text => text.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
function render() {
  results.replaceChildren();
  results.scrollTop=0;
  const term = normalize(input.value.trim());
  const matches = [];
  if (!term || !index) {
    document.querySelectorAll('#sidebar a').forEach(a => results.append(a.cloneNode(true)));
    return;
  }
  for (const [url,section,title,text] of index) {
    const score = normalize(title).includes(term) ? 0 : normalize(section).includes(term) ? 1 : 2;
    const pos = normalize(text).indexOf(term);
    if (pos < 0 && score === 2) continue;
    const anchor = document.createElement('a');
    anchor.href = url;
    const start = pos > 55 ? text.lastIndexOf(' ',pos-55)+1 : 0;
    const end = text.indexOf(' ',Math.max(0,pos)+100);
    const snippet = (start ? '…' : '') + (end < 0 ? text.slice(start) : text.slice(start,end)+'…');
    for (const [tag,content] of [['small',section],['b',title],['p',snippet]]) {
      const row = document.createElement(tag);
      row.textContent = content;
      anchor.append(row);
    }
    matches.push({anchor,score});
  }
  for (const match of matches.sort((a,b) => a.score-b.score).slice(0,20)) results.append(match.anchor);
  if (!matches.length) {
    const message = document.createElement('p');
    message.textContent = results.dataset.empty;
    results.append(message);
  }
}
async function search() {
  if (gallery.open) gallery.close();
  showMenu(false);
  if (!dialog.open) dialog.showModal();
  input.select();
  render();
  if (!index) {
    const response = await fetch('search.json');
    if (response.ok) { index = await response.json(); render(); }
  }
}
$('#search').onclick = search;
input.oninput = render;
dialog.addEventListener('click',e => {
  if (e.target === dialog || e.target.closest('a')) dialog.close();
});
document.addEventListener('keydown',e => {
  if ($('#test-dialog')?.open) return;
  if ((e.key.toLowerCase() === 'k' && (e.metaKey || e.ctrlKey)) || (e.key === '/' && !dialog.open)) {
    e.preventDefault();
    search();
  }
  if (e.key === 'Escape') showMenu(false);
  if (!dialog.open) return;
  if (e.key === 'Escape') {
    e.preventDefault();
    dialog.close();
    return;
  }
  if (e.key === 'Enter' && document.activeElement === input) {
    e.preventDefault();
    results.querySelector('a')?.click();
  }
  if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
    e.preventDefault();
    const links = [...results.querySelectorAll('a')];
    const current = links.indexOf(document.activeElement);
    const next = current + (e.key === 'ArrowDown' ? 1 : -1);
    (links[next] || input).focus();
  }
});

const gallery = $('#gallery');
const photos = JSON.parse($('#photos').textContent);
const area = $('.photo-area');
const photo = new Image();
const zoom = $('#photo-zoom');
let currentPhoto = 0;
function setZoom(enabled) {
  zoom.setAttribute('aria-pressed',String(enabled));
  area.classList.toggle('original',enabled);
  area.scrollTo(0,0);
}
function displayPhoto(position) {
  currentPhoto = (position + photos.length) % photos.length;
  const [src,caption,url,title] = photos[currentPhoto];
  photo.alt = caption;
  photo.src = src;
  area.replaceChildren(photo);
  setZoom(false);
  $('#photo-count').textContent = (currentPhoto+1) + ' / ' + photos.length;
  const link = document.createElement('a');
  link.href = url;
  link.textContent = title;
  link.onclick = () => gallery.close();
  $('#photo-caption').replaceChildren(caption + ' · ',link);
}
document.querySelectorAll('figure.screenshot a, .stage .desktop').forEach(link => {
  const pos = photos.findIndex(([src]) => src === link.getAttribute('href'));
  if (pos < 0 || !gallery.showModal) return;
  link.setAttribute('aria-haspopup','dialog');
  link.onclick = e => {
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    e.preventDefault();
    displayPhoto(pos);
    gallery.showModal();
  };
});
$('#next-photo').onclick = () => displayPhoto(currentPhoto+1);
$('#back-photo').onclick = () => displayPhoto(currentPhoto-1);
$('#close-photo').onclick = () => gallery.close();
zoom.onclick = photo.onclick = () => setZoom(!area.classList.contains('original'));
gallery.onclick = e => { if (e.target === gallery) gallery.close(); };
gallery.onkeydown = e => {
  if (e.target === area && area.classList.contains('original')) return;
  if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
    e.preventDefault();
    displayPhoto(currentPhoto + (e.key === 'ArrowLeft' ? -1 : 1));
  }
};
