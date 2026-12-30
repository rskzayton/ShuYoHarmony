export enum ShuYoTabId {
  HOME = 'home',
  RATE = 'rate',
  PROGRESS = 'progress',
  SCHEDULE = 'schedule'
}

export enum ShuYoCampusSystem {
  UNDERGRADUATE = 'undergraduate',
  GRADUATE = 'graduate'
}

export interface ShuYoAcademicTerm {
  yearCode: string;
  termCode: string;
  academicYearName: string;
  termName: string;
  studentName: string;
  studentId: string;
  className: string;
}

export interface ShuYoCourseSession {
  id: string;
  courseName: string;
  courseCode: string;
  teachingClassId: string;
  teacherName: string;
  campus: string;
  location: string;
  weekday: number;
  startSection: number;
  endSection: number;
  sections: number[];
  weeks: number[];
  weekText: string;
  credit: string;
  note: string;
  isManual: boolean;
}

export interface ShuYoUntimedCourse {
  id: string;
  courseName: string;
  teacherName: string;
  campus: string;
  weeks: number[];
  weekText: string;
  summary: string;
  credit: string;
}

export interface ShuYoScheduleData {
  term: ShuYoAcademicTerm;
  sessions: ShuYoCourseSession[];
  untimedCourses: ShuYoUntimedCourse[];
  fetchedAt: string;
  maxWeek: number;
}

export interface ShuYoScheduleCollection {
  id: string;
  title: string;
  schedule: ShuYoScheduleData;
  isPrimary: boolean;
  updatedAt: string;
}

export interface ShuYoProgressCourse {
  id: string;
  code: string;
  name: string;
  status: string; // '1'=在修, '2'=未通过/待修, '3'=未修, '4'=已修
  statusLabel: string;
  credits: string;
  grade: string;
  gradePoint: string;
  academicYear: string;
  term: string;
  nature: string;
  hours: string;
}

export interface ShuYoProgressNode {
  id: string;
  parentId: string;
  name: string;
  requiredCredits: number;
  earnedCredits: number;
  passed: boolean;
  courseKind: string;
  isLeaf: boolean;
  courses: ShuYoProgressCourse[];
}

export interface ShuYoRankingInfo {
  academicYear: string;
  term: string;
  collegeName: string;
  majorName: string;
  collegeRank: number;
  collegeCount: number;
  majorRank: number;
  majorCount: number;
}

export interface ShuYoProgressSummary {
  studentId: string;
  gpa: string;
  plannedCourses: number;
  passedCourses: number;
  ongoingCourses: number;
  notTakenCourses: number;
  nodes: ShuYoProgressNode[];
  ranking: ShuYoRankingInfo;
  isLoaded: boolean;
}

export interface ShuYoAnnouncementBlock {
  blockType: string; // 'text' | 'image' | 'link' | 'table'
  blockValue: string;
  alt?: string;
  label?: string;
  rows?: string[][];
  imageWidth?: number;
  imageHeight?: number;
}

export interface ShuYoAnnouncementItem {
  id: string;
  title: string;
  url: string;
  summary: string;
  dateText: string;
  sourceName: string;
  author: string;
  department: string;
  blocks: ShuYoAnnouncementBlock[];
}

export interface ShuYoClassroomBuilding {
  id: number;
  name: string;
  fullName: string;
  campusName: string;
}

export interface ShuYoClassroomSection {
  index: number;
  startTime: string;
  endTime: string;
}

export interface ShuYoClassroomCourseSlot {
  courseName: string;
  teacherName: string;
  startSection: number;
  endSection: number;
}

export interface ShuYoClassroomRoom {
  id: number;
  name: string;
  floorName: string;
  courseSlots: ShuYoClassroomCourseSlot[];
}

export interface ShuYoCampusCardInfo {
  studentId: string;
  holderName: string;
  cardStatus: string;
  balance: number;
  validUntil: string;
  isLoaded: boolean;
}

export interface ShuYoCampusCardBill {
  id: string;
  merchantName: string;
  payTime: string;
  amount: number;
}

export interface ShuYoDailySpending {
  dateLabel: string;
  totalAmount: number;
}

export interface ShuYoLibraryVenue {
  id: string;
  name: string;
  campusName: string;
  areaNames: string[];
}

export interface ShuYoLibrarySeat {
  id: string;
  seatLabel: string;
  areaId: string;
  isBusy: boolean;
  isDisabled: boolean;
  isBooked: boolean;
}

export interface ShuYoLibraryArea {
  id: string;
  name: string;
  totalCount: number;
  freeCount: number;
  seats: ShuYoLibrarySeat[];
}

export interface ShuYoLibraryBookingRecord {
  id: string;
  venueId: string;
  venueName: string;
  areaId: string;
  areaName: string;
  seatId: string;
  seatLabel: string;
  day: string;
  beginTime: string;
  endTime: string;
  status: string; // 'BOOKING' | 'IN_USE' | 'FINISHED' | 'CANCEL'
  statusLabel?: string; // 如 '待签到' | '在座' | '暂离' | '已退座' | '已结束' | '已取消'
  canCancel?: boolean;
  canFinish?: boolean;
}

export interface ShuYoMapPoint {
  x: number;
  y: number;
}

export interface ShuYoMapView {
  zoom: number;
  center: ShuYoMapPoint;
}

export interface ShuYoMapGeoTransform {
  a: number;
  b: number;
  c: number;
  d: number;
  e: number;
  f: number;
}

export interface ShuYoMapCoordinate {
  longitude: number;
  latitude: number;
}

export interface ShuYoMapLocationPoint {
  x: number;
  y: number;
  accuracy: number;
}

export interface ShuYoCampusInfo {
  id: string;
  name: string;
  assetPath: string;
  viewBox: number[];
  initialView: ShuYoMapView;
  backgroundColor: string;
  hasGeoTransform: boolean;
  geoTransform: ShuYoMapGeoTransform;
  metersPerMapUnit: number;
}

export interface ShuYoMapFact {
  factLabel: string;
  factValue: string;
}

export interface ShuYoCampusMapPlace {
  id: string;
  campusId: string;
  name: string;
  kind: string;
  address: string;
  description: string;
  aliases: string[];
  featureIds: string[];
  facts: ShuYoMapFact[];
  hasPoint: boolean;
  pointX: number;
  pointY: number;
}

export interface ShuYoCampusMapData {
  version: string;
  campuses: ShuYoCampusInfo[];
  places: ShuYoCampusMapPlace[];
}

export interface ShuYoCampusMapParam {
  queryLocation?: string;
  campusHint?: string;
  placeId?: string;
}

export interface ShuYoOtpToken {
  code: string;
  account: string;
  remaining: number;
  period: number;
}

export interface ShuYoRateOption {
  key: string;
  label: string;
}

export interface ShuYoRateQuestion {
  key: string;
  title: string;
  multiple: boolean;
  required: boolean;
  maxSelections: number;
  options: ShuYoRateOption[];
}

export interface ShuYoRateOptionStat {
  key: string;
  label: string;
  count: number;
  percent: number;
  isTop: boolean;
}

export interface ShuYoRateQuestionStat {
  key: string;
  title: string;
  answered: number;
  options: ShuYoRateOptionStat[];
}

export enum ShuYoRateSortMode {
  DEFAULT = 'default',
  SCORE = 'score',
  REVIEW_COUNT = 'review_count'
}

export enum ShuYoRateCourseCategory {
  MAJOR = 'major',
  MAJOR_ELECTIVE = 'major_elective',
  GENERAL = 'general',
  PUBLIC = 'public',
  OTHER = 'other'
}

export interface ShuYoRateUnitItem {
  id: string;
  courseId: string;
  courseName: string;
  college: string;
  credits: string;
  teacherId: string;
  teacherName: string;
  reviewCount: number;
  average: number;
  lastReviewedText: string;
  tags: string[];
  isCourseSummary?: boolean;
  teacherCount?: number;
}

export interface ShuYoRateCourseSummary {
  id: string;
  name: string;
  college: string;
  credits: string;
  teacherCount: number;
  reviewCount: number;
  average: number;
}

export interface ShuYoRateRankingPage {
  key: string;
  title: string;
  subcategories: string[];
  total: number;
  page: number;
  pageSize: number;
  items: ShuYoRateUnitItem[];
}

export interface ShuYoRateCourseDetail {
  courseId: string;
  courseName: string;
  college: string;
  credits: string;
  natures: string[];
  units: ShuYoRateUnitItem[];
}

export interface ShuYoRateReviewRecord {
  id: string;
  unitId: string;
  overall: number;
  answers: Record<string, string[]>;
  comment: string;
  updatedAt: string;
}

export interface ShuYoRateRankingCategory {
  key: string;
  title: string;
  total: number;
  items: ShuYoRateUnitItem[];
}

export interface ShuYoRateUnitDetail {
  unit: ShuYoRateUnitItem;
  stats: ShuYoRateQuestionStat[];
}

export interface ShuYoRateHomeData {
  recent: ShuYoRateUnitItem[];
  rankingTitle: string;
  rankingItems: ShuYoRateUnitItem[];
  rankings: ShuYoRateRankingCategory[];
  colleges: string[];
  questions: ShuYoRateQuestion[];
}

export enum ShuYoHomeModuleId {
  TODAY_COURSE = 'today_course',
  CAMPUS_CARD = 'campus_card',
  ANNOUNCEMENTS = 'announcements',
  CAMPUS_TOOLS = 'campus_tools'
}

export interface ShuYoHomeLayoutItem {
  id: ShuYoHomeModuleId;
  title: string;
  subtitle: string;
  enabled: boolean;
}

export interface ShuYoContributor {
  login: string;
  displayName: string;
  avatarUrl: string;
  profileUrl: string;
  commits: number;
  additions: number;
  deletions: number;
}

// Navigation Route Parameter Interfaces (ArkTS strict typing, no inline object literals in pushDestination)
export interface ShuYoRateDetailParam {
  unitId: string;
}

export interface ShuYoRatePublishParam {
  unitId: string;
  courseName: string;
  teacherName: string;
}

export interface ShuYoScheduleEditorParam {
  sessionId: string;
  defaultWeekday: number;
}

export interface ShuYoLoginPageParam {
  sourceLabel: string;
}

export interface ShuYoEmptyParam {
  tag: string;
}

export interface ShuYoVodTerm {
  id: number;
  name: string;
  academicYear: string;
  termNumber: number;
  isCurrent: boolean;
  academicYearLabel: string;
  seasonLabel: string;
  startDateMs: number;
  endDateMs: number;
  teachingWeekCount: number;
}

export interface ShuYoVodCourse {
  teachingClassId: number;
  termId: number;
  name: string;
  teachingClassName: string;
  code: string;
  teacherNames: string[];
  teacherLabel: string;
  lessonCount: number;
  coverUrl: string;
  isLive: boolean;
  liveLessonId: number;
}

export interface ShuYoVodLesson {
  id: number;
  teachingClassId: number;
  name: string;
  courseName: string;
  courseCode: string;
  teacherLabel: string;
  beginTimeMs: number;
  endTimeMs: number;
  dateLabel: string;
  timeRangeLabel: string;
  weekNumber: number;
  weekday: number;
  sectionNumber: number;
  sectionLabel: string;
  classroom: string;
  watchPercent: string;
  isPlayable: boolean;
  isLive: boolean;
  isLiveAvailable: boolean;
  isGenerating: boolean;
  isListed: boolean;
  statusLabel: string;
}

export interface ShuYoVodView {
  viewNumber: number;
  label: string;
  url: string;
}

export interface ShuYoVodPlayback {
  lessonId: number;
  teachingClassId: number;
  title: string;
  views: ShuYoVodView[];
  lastPositionSec: number;
  isLive: boolean;
  description: string;
}

export interface ShuYoVodPptSlide {
  id: string;
  imageUrl: string;
  positionSec: number;
  timeLabel: string;
  text: string;
}

export interface ShuYoVodPlayerParam {
  teachingClassId: number;
  termId: number;
  courseName: string;
  courseCode: string;
  teacherLabel: string;
  initialLessonId: number;
  isLive: boolean;
  fromSearch: boolean;
}

export interface ShuYoExamTermOption {
  key: string;
  yearCode: string;
  termCode: string; // '3' | '12' | '16' | '32' | 'ALL'
  academicYearName: string;
  termName: string;
  label: string;
}

export interface ShuYoExamItem {
  id: string;
  courseCode: string;
  courseName: string;
  examName: string;
  examTime: string;
  examDate: string;
  timeRangeText: string;
  location: string;
  campus: string;
  seatNumber: string;
  examMethod: string;
  teacherName: string;
  teachingClass: string;
  college: string;
  credit: string;
  retakeMark: string;
  paperCode: string;
  remark: string;
  academicYearName: string;
  termName: string;
}
