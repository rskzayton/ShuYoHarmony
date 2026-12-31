'use strict';

// ==================== 1. 双主题两态切换（遵循系统偏好 + localStorage 持久化） ====================
const metaScheme = document.querySelector('meta[name="color-scheme"]');
const themeToggle = document.querySelector('#themeToggle');
const mqlDark = window.matchMedia('(prefers-color-scheme: dark)');

if (metaScheme && themeToggle) {
  const getRenderedScheme = () => {
    const val = metaScheme.content;
    if (val === 'light' || val === 'dark') return val;
    return mqlDark.matches ? 'dark' : 'light';
  };

  themeToggle.addEventListener('click', () => {
    const current = getRenderedScheme();
    const target = current === 'dark' ? 'light' : 'dark';
    const system = mqlDark.matches ? 'dark' : 'light';
    try {
      if (target === system) {
        localStorage.removeItem('color-scheme');
        metaScheme.content = 'light dark';
      } else {
        localStorage.setItem('color-scheme', target);
        metaScheme.content = target;
      }
    } catch {
      metaScheme.content = target;
    }
  });

  window.addEventListener('storage', (e) => {
    if (e.key === 'color-scheme') {
      metaScheme.content = (e.newValue === 'light' || e.newValue === 'dark') ? e.newValue : 'light dark';
    }
  });
}

// ==================== 2. 三校区列车进站与 Solari 机械翻页演示 ====================
const demoConsole = document.querySelector('#demoConsole');
if (demoConsole) {
  const CAMPUS_DATA = {
    baoshan: {
      code: '7',
      lineLabel: 'LINE 7',
      color: '#ff6900',
      stripe: '#0078be',
      building: 'DJ 楼',
      station: '上海地铁 7 号线 · 上海大学站 / 南陈路站',
      headline: '即将进站 · 下一节课程将于 12 分钟后开始',
      time: '08:00',
      room: 'DJ302',
      countdown: '12MIN'
    },
    yanchang: {
      code: '1',
      lineLabel: 'LINE 1',
      color: '#e4002b',
      stripe: '#d6083b',
      building: '行健楼',
      station: '上海地铁 1 号线 · 延长路站',
      headline: '即将进站 · 下一节课程将于 08 分钟后开始',
      time: '10:00',
      room: 'XJ401',
      countdown: '08MIN'
    },
    jiading: {
      code: '11',
      lineLabel: 'LINE 11',
      color: '#76232f',
      stripe: '#004b87',
      building: '文博楼',
      station: '上海地铁 11 号线 · 嘉定北 / 嘉定西',
      headline: '即将进站 · 下一节课程将于 15 分钟后开始',
      time: '13:30',
      room: 'WB205',
      countdown: '15MIN'
    }
  };

  let activeCampus = 'baoshan';
  const railStage = document.querySelector('#railStage');
  const badge = document.querySelector('#railStationBadge');
  const headline = document.querySelector('#arrivalHeadline');
  const lineTag = document.querySelector('#arrivalLineTag');
  const metaStripe = document.querySelector('#metaStripe');
  const metaBuilding = document.querySelector('#metaBuilding');
  const metaStation = document.querySelector('#metaStation');
  const trainBands = [
    document.querySelector('#trainBand1'),
    document.querySelector('#trainBand2'),
    document.querySelector('#trainBand3')
  ];

  const renderSolariRow = (field, text, animate) => {
    const row = demoConsole.querySelector(`.solari-row[data-field="${field}"]`);
    if (!row) return;
    row.innerHTML = '';
    Array.from(text).forEach((ch, idx) => {
      const tile = document.createElement('span');
      tile.className = ch === ':' ? 'flap colon' : 'flap';
      tile.textContent = ch;
      row.appendChild(tile);
      if (animate && ch !== ':') {
        setTimeout(() => tile.classList.add('flipping'), idx * 50);
      }
    });
  };

  const applyCampus = (key, animate = true) => {
    activeCampus = key;
    const d = CAMPUS_DATA[key];
    demoConsole.style.setProperty('--active-line', d.color);
    badge.textContent = d.code;
    badge.style.background = d.color;
    trainBands.forEach((b) => b && b.setAttribute('fill', d.color));
    headline.textContent = d.headline;
    lineTag.textContent = d.lineLabel;
    metaStripe.style.background = d.stripe;
    metaBuilding.textContent = d.building;
    metaStation.textContent = d.station;

    demoConsole.querySelectorAll('.campus-tab').forEach((btn) => {
      btn.setAttribute('aria-pressed', String(btn.dataset.campus === key));
    });

    renderSolariRow('time', d.time, animate);
    renderSolariRow('room', d.room, animate);
    renderSolariRow('countdown', d.countdown, animate);

    railStage.classList.remove('arrived');
    void railStage.offsetWidth;
    requestAnimationFrame(() => railStage.classList.add('arrived'));
  };

  demoConsole.querySelectorAll('.campus-tab').forEach((btn) => {
    btn.addEventListener('click', () => applyCampus(btn.dataset.campus, true));
  });
  document.querySelector('#replayTrainBtn').addEventListener('click', () => applyCampus(activeCampus, true));
  railStage.addEventListener('click', () => applyCampus(activeCampus, true));

  applyCampus('baoshan', false);
  setTimeout(() => railStage.classList.add('arrived'), 120);
}

// ==================== 3. 示例课表星期切换（保留原站真实课程示例） ====================
const schedule = document.querySelector('#schedule');
if (schedule) {
  const buttons = document.querySelectorAll('.days button');
  const week = [
    [
      ['08:00', '高等数学', '宝山校区 · A102', 'A 102', '#e4002b'],
      ['10:00', '大学英语', '宝山校区 · B301', 'B 301', '#1e9e49'],
      ['15:00', '体育', '宝山校区 · 体育馆', 'GYM', '#ff6900']
    ],
    [
      ['08:00', '生物化学', '宝山校区 · AJ103', 'AJ 103', '#e4002b'],
      ['13:00', '制药工程原理', '宝山校区 · D205', 'D 205', '#0078be'],
      ['18:00', '图书馆自习', '校本部 · 阅览室', 'LIB', '#14b8a6']
    ],
    [
      ['10:00', '微生物学', '宝山校区 · B205', 'B 205', '#1e9e49'],
      ['13:00', '有机化学实验', '宝山校区 · 实验楼', 'LAB', '#76232f'],
      ['19:00', '小组研讨', '校本部 · 研讨室', 'ROOM', '#1a5fd0']
    ],
    [
      ['08:00', '大学物理', '宝山校区 · AJ201', 'AJ 201', '#e4002b'],
      ['10:00', '生物化学', '宝山校区 · AJ103', 'AJ 103', '#e4002b'],
      ['15:00', '图书馆自习', '校本部 · 二楼阅览室', '2F', '#14b8a6']
    ],
    [
      ['10:00', '工程制图', '宝山校区 · C101', 'C 101', '#1ca3ec'],
      ['13:00', '药物分析', '宝山校区 · D205', 'D 205', '#0078be'],
      ['16:00', '社团活动', '宝山校区 · 活动中心', 'CLUB', '#ff6900']
    ]
  ];

  buttons.forEach((button, day) => {
    button.disabled = false;
    button.setAttribute('aria-label', '示例课表，10 月 ' + (12 + day) + ' 日');
    button.addEventListener('click', () => {
      buttons.forEach((el) => el.setAttribute('aria-pressed', String(el === button)));
      Array.from(schedule.children).forEach((slot, i) => {
        const [time, title, place, code, color] = week[day][i];
        slot.querySelector('time').textContent = time;
        slot.querySelector('b').textContent = title;
        slot.querySelector('.slot-info span').textContent = place;
        const badge = slot.querySelector('.signage-box');
        badge.innerHTML = `<span class="signage-stripe" style="background:${color};height:11px;"></span>${code}`;
      });
    });
  });
}

// ==================== 4. 原生灯箱 Dialog（含 closedby="any" 回退） ====================
const lightbox = document.querySelector('#lightbox');
if (lightbox) {
  const lightboxImg = document.querySelector('#lightboxImg');
  const lightboxTitle = document.querySelector('#lightboxTitle');
  const lightboxClose = document.querySelector('#lightboxClose');

  const openLightbox = (img) => {
    lightboxImg.src = img.currentSrc || img.src;
    lightboxImg.alt = img.alt;
    lightboxTitle.textContent = img.dataset.lightboxTitle || img.alt;
    lightbox.showModal();
  };

  document.querySelectorAll('.hero-frame img, [data-open-lightbox] img').forEach((img) => {
    img.addEventListener('click', () => openLightbox(img));
  });
  lightboxClose.addEventListener('click', () => lightbox.close());

  if (!('closedBy' in HTMLDialogElement.prototype)) {
    lightbox.addEventListener('click', (event) => {
      if (event.target !== lightbox) return;
      const rect = lightbox.getBoundingClientRect();
      const inside = (
        rect.top <= event.clientY &&
        event.clientY <= rect.top + rect.height &&
        rect.left <= event.clientX &&
        event.clientX <= rect.left + rect.width
      );
      if (!inside) lightbox.close();
    });
  }
}

// ==================== 5. 反馈页邮箱复制（保留原站点功能） ====================
const copy = document.querySelector('#copy');
if (copy && navigator.clipboard) {
  copy.hidden = false;
  copy.addEventListener('click', async () => {
    const email = document.querySelector('.address a').textContent;
    try {
      await navigator.clipboard.writeText(email);
      copy.textContent = '已复制';
    } catch {
      copy.textContent = '请手动复制';
    }
    document.querySelector('#copy-status').textContent = copy.textContent;
  });
}
