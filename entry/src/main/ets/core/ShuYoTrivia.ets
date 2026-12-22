import { ShanghaiClock } from './ShanghaiClock';

/**
 * 上海大学校史与校园冷知识条目数据结构。
 */
export interface ShuYoTriviaItem {
  id: number;
  tag: string;
  title: string;
  teaser: string;
  body: string;
}

/**
 * 内置经核实与润色的 10 条上海大学校史/校园小彩蛋数据及随机索引工具。
 */
export class ShuYoTrivia {
  static readonly items: ShuYoTriviaItem[] = [
    {
      id: 1,
      tag: '1994 · 四校合并',
      title: '庆典上的 Intel 来宾',
      teaser: '1994 年新上海大学成立大会议程里，竟有美国 Intel 公司总裁代表登台致辞！',
      body: '你知道吗？1994 年 5 月 27 日，新上海大学四校合并成立大会在上海展览中心友谊会堂隆重举行——在正式议程第十二项中，特意安排了「来宾代表、美国 Intel 公司总裁代表林志炫讲话」，堪称当年最具科技跨界色彩的高校庆典之一。'
    },
    {
      id: 2,
      tag: '1972–1979 · 院校渊源',
      title: '与上理工曾是一家',
      teaser: '1972 至 1979 年间，上海工业大学前身曾与上海理工大学前身合并办学。',
      body: '在 1972 至 1979 年间，上海大学前身之一——原上海工学院曾与上海机械学院（今上海理工大学前身）合并办学，两校一度合为一体；直至 1979 年原上海工学院恢复建制并更名为「上海工业大学」，这段同根岁月才各自续写新篇。'
    },
    {
      id: 3,
      tag: '1983 · 复校溯源',
      title: '源自复旦分校的文脉',
      teaser: '1983 年复校的原上海大学，以复旦大学分校等院校为基础组建而成。',
      body: '1983 年复办的「原上海大学」，是在复旦大学分校（与上海外国语学院分校、华东师范大学分校、上海美专等院校）的基础上合并组建而成——其中复旦大学分校正是文学院等院系的重要前身。'
    },
    {
      id: 4,
      tag: '1926 · 红色学府',
      title: '走出过一位国家主席',
      teaser: '素有「文有上大，武有黄埔」美誉的老上大，曾培养过一位国家主席。',
      body: '素有「文有上大，武有黄埔」美誉的早期上海大学英才辈出，曾培养过一位中华人民共和国主席——杨尚昆同志（1926 年考入上海大学社会学系学习）。'
    },
    {
      id: 5,
      tag: '1924 · 校园脉络',
      title: '上外虹口校区的上大渊源',
      teaser: '今日上外虹口校区沿用的持志大学旧址，最初由原上大部分师生创办。',
      body: '今日上海外国语大学虹口校区所沿用的原持志大学旧址，其实与老上大颇有渊源：1924 年，原上海大学学务长何世桢率部分师生离校，在西体育会路创办了持志大学，这座校园后来在 1950 年迎来了上外前身入驻。'
    },
    {
      id: 6,
      tag: '1936 · 学籍追认',
      title: '视同国立大学毕业生',
      teaser: '1936 年学籍追认后，早期上海大学毕业生视同国立大学学生待遇。',
      body: '早期上海大学虽在 1927 年被迫停办，但 1936 年 3 月经首任校长于右任提案，国民党中央执行委员会正式通过决议，追认原上海大学学生学籍——此后上海大学毕业生均视同国立大学学生待遇。'
    },
    {
      id: 7,
      tag: '三校区 · 地理巧合',
      title: '三点一线的校园坐标',
      teaser: '把延长校区和嘉定校区连成一条直线——宝山校区几乎正好落在线上！',
      body: '打开地图把延长校区与嘉定校区连成一条直线——你会惊喜地发现，宝山主校区几乎正好落在这条连线上！从老上工大（延长）到老上科大（嘉定），新上大（宝山）恰好串联起了三座校区的空间轴线。'
    },
    {
      id: 8,
      tag: '陕西北路 · 建筑奇缘',
      title: '藏在犹太教堂里的校史',
      teaser: '其实，上海大学的前身还曾在陕西北路的犹太教堂大院里办过学。',
      body: '其实，上海大学的前身还曾在犹太教堂里办过学！1960 年，后并入上海大学成为美术学院的上海市美术专科学校曾迁入陕西北路 500 号（远东著名的西摩会堂/拉结会堂大院）开展教学；早年老上大也曾迁址西摩路一带，与这条老马路结下不解之缘。'
    },
    {
      id: 9,
      tag: '1994 · 十一校区',
      title: '「上海有多大，上大有多大」',
      teaser: '四校合并初期，上海大学曾分散拥有 11 个校区，横跨上海 9 个区县！',
      body: '1994 年四校合并之初，上海大学总占地虽为 1400 亩，却足足分散在 11 个校区、横跨上海 9 个区县！那些年上海人常调侃说「上海有多大，上海大学有多大」——直到 1996 年宝山新校区选址落地，才逐步开启集中办学的现代校园时代。'
    },
    {
      id: 10,
      tag: '徐家汇 · 蒲西路 150 号',
      title: '在徐家汇天主堂旁学外语',
      teaser: '上海大学外国语学院曾在徐家汇天主堂紧邻的蒲西路 150 号办学！',
      body: '上海大学还曾在徐家汇天主堂旁边教授外国语！早年的上海大学外国语学院校址就设在徐汇区蒲西路 150 号，与著名的徐家汇天主堂（蒲西路 158 号）仅一步之遥，在钟声与书声交织的街巷里培养了一代代外语学子。'
    }
  ];

  /**
   * 随机抽取一条冷知识索引（用于开盲盒式彩蛋展示）。
   */
  static pickRandomIndex(): number {
    const count = ShuYoTrivia.items.length;
    if (count <= 0) {
      return 0;
    }
    return Math.floor(Math.random() * count);
  }

  /**
   * 根据东八区日期天数挑选当日默认展示的冷知识索引。
   */
  static pickInitialIndex(nowMs: number = Date.now()): number {
    const count = ShuYoTrivia.items.length;
    if (count === 0) {
      return 0;
    }
    const dayIndex = Math.floor((nowMs + ShanghaiClock.offsetMs) / ShanghaiClock.dayMs);
    return ((dayIndex % count) + count) % count;
  }

  static getItem(index: number): ShuYoTriviaItem {
    const count = ShuYoTrivia.items.length;
    const safeIdx = ((index % count) + count) % count;
    return ShuYoTrivia.items[safeIdx];
  }

  static nextIndex(current: number): number {
    return (current + 1) % ShuYoTrivia.items.length;
  }

  static prevIndex(current: number): number {
    const count = ShuYoTrivia.items.length;
    return (current - 1 + count) % count;
  }

  static randomDifferentIndex(current: number): number {
    const count = ShuYoTrivia.items.length;
    if (count <= 1) {
      return 0;
    }
    const offset = 1 + Math.floor(Math.random() * (count - 1));
    return (current + offset) % count;
  }
}
