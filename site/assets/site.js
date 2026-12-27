'use strict';

const schedule = document.querySelector('#schedule');
if (schedule) {
  const buttons = document.querySelectorAll('.days button');
  const week = [
    [['08:00', '高等数学', '宝山校区 · A102'], ['10:00', '大学英语', '宝山校区 · B301'], ['15:00', '体育', '宝山校区 · 体育馆']],
    Array.from(schedule.children, slot => Array.from(slot.querySelectorAll('time,b,span'), el => el.textContent)),
    [['10:00', '微生物学', '宝山校区 · B205'], ['13:00', '有机化学实验', '宝山校区 · 实验楼'], ['19:00', '小组研讨', '校本部 · 研讨室']],
    [['08:00', '大学物理', '宝山校区 · AJ201'], ['10:00', '生物化学', '宝山校区 · AJ103'], ['15:00', '图书馆自习', '校本部 · 二楼阅览室']],
    [['10:00', '工程制图', '宝山校区 · C101'], ['13:00', '药物分析', '宝山校区 · D205'], ['16:00', '社团活动', '宝山校区 · 活动中心']]
  ];
  buttons.forEach((button, day) => {
    button.disabled = false;
    button.setAttribute('aria-label', '示例课表，10 月 ' + (12 + day) + ' 日');
    button.addEventListener('click', () => {
      buttons.forEach(el => el.setAttribute('aria-pressed', String(el === button)));
      Array.from(schedule.children).forEach((slot, i) => {
        slot.querySelectorAll('time,b,span').forEach((el, j) => {
          el.textContent = week[day][i][j];
        });
      });
    });
  });
}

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
