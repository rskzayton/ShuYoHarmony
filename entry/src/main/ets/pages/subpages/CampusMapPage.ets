import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { geoLocationManager } from '@kit.LocationKit';
import {
  ShuYoCampusInfo,
  ShuYoCampusMapData,
  ShuYoCampusMapParam,
  ShuYoCampusMapPlace,
  ShuYoMapFact,
  ShuYoMapLocationPoint,
  ShuYoMapPoint,
  ShuYoMapView
} from '../../models/ShuYoModels';
import { ShuYoCampusTransitMeta, ShuYoSignageHelpers } from '../../core/ShuYoSignageHelpers';
import { CampusLocationService } from '../../services/CampusLocationService';
import { CampusMapService } from '../../services/CampusMapService';
import { JsonHelpers } from '../../services/JsonHelpers';
import { ShuYoWindowState } from '../../core/WindowAdaptiveState';
import { ShuYoAppStore } from '../../store/ShuYoAppStore';
import { ShuYoTopBar } from '../../components/ShuYoCommonViews';
import { ShuYoLineCircleBadge, ShuYoRoomBoxBadge } from '../../components/ShuYoSignageBadges';

interface ShuYoMapCanvasPlacePayload {
  id: string;
  featureIds: string[];
  point?: ShuYoMapPoint;
}

interface ShuYoMapCanvasLoadPayload {
  campusId: string;
  svg: string;
  viewBox: number[];
  initialView: ShuYoMapView;
  backgroundColor: string;
  debug: boolean;
  places: ShuYoMapCanvasPlacePayload[];
  bottomInset: number;
  cachedGestures: boolean;
  active: boolean;
}

interface ShuYoMapCanvasUpdatePayload {
  selectedId: string;
  accent: string;
  bottomInset: number;
  focus: boolean;
  focusPoint?: ShuYoMapPoint;
  location?: ShuYoMapLocationPoint;
  active: boolean;
}

class ShuYoMapJsBridge {
  private onMessageCb: (msg: string) => void;

  constructor(cb: (msg: string) => void) {
    this.onMessageCb = cb;
  }

  postMessage(msg: string): void {
    this.onMessageCb(msg);
  }
}

@Builder
export function CampusMapPageBuilder(): void {
  CampusMapPage()
}

@ComponentV2
export struct CampusMapPage {
  @Local navStack: NavPathStack = new NavPathStack();
  @Local mapData: ShuYoCampusMapData = { version: '', campuses: [], places: [] };
  @Local selectedCampusId: string = 'baoshan';
  @Local selectedPlace: ShuYoCampusMapPlace | undefined = undefined;
  @Local showPlaceSheet: boolean = false;
  @Local showPlaceList: boolean = false;
  @Local searchQuery: string = '';
  @Local webReady: boolean = false;
  @Local isLocating: boolean = false;
  @Local hasDeviceLocation: boolean = false;
  private store: ShuYoAppStore = ShuYoAppStore.instance();
  private win: ShuYoWindowState = ShuYoWindowState.instance();
  private webController: webview.WebviewController = new webview.WebviewController();
  private loadedCampusInWeb: string = '';
  private lastWgsLng: number = 0;
  private lastWgsLat: number = 0;
  private lastAccuracyMeters: number = 0;
  private watchCallback: ((loc: geoLocationManager.Location) => void) | undefined = undefined;
  private wasWatchingBeforeHide: boolean = false;
  private pendingParam: ShuYoCampusMapParam | undefined = undefined;
  private pendingRouteApplied: boolean = false;
  private mapBridge: ShuYoMapJsBridge = new ShuYoMapJsBridge((msg: string) => {
    this.handleBridgeMessage(msg);
  });

  aboutToAppear(): void {
    this.mapData = CampusMapService.loadMapData();
    if (this.mapData.campuses.length > 0) {
      this.selectedCampusId = this.mapData.campuses[0].id;
    }
  }

  aboutToDisappear(): void {
    this.wasWatchingBeforeHide = false;
    if (this.watchCallback !== undefined) {
      CampusLocationService.stopWatching(this.watchCallback);
      this.watchCallback = undefined;
    }
    try {
      this.webController.deleteJavaScriptRegister('ShuyoMap');
    } catch (_err) {
      // 忽略 WebView 桥接注销异常
    }
  }

  private static serializeForWebJs(payload: Object): string {
    return JSON.stringify(payload)
      .replace(new RegExp('<', 'g'), '\\u003c')
      .replace(new RegExp('>', 'g'), '\\u003e')
      .replace(new RegExp('\\u2028', 'g'), '\\u2028')
      .replace(new RegExp('\\u2029', 'g'), '\\u2029');
  }

  private handleBridgeMessage(msg: string): void {
    if (msg.length === 0 || msg.length > 4096) {
      return;
    }
    const obj = JsonHelpers.parseObject(msg);
    if (obj === undefined) {
      return;
    }
    const msgType = JsonHelpers.str(obj, 'type');
    if (msgType === 'ready') {
      this.webReady = true;
      this.syncCampusToWeb(false);
      this.applyPendingRouteParam();
    } else if (msgType === 'place') {
      const pid = JsonHelpers.str(obj, 'id');
      if (pid.length === 0 || pid.length > 128) {
        return;
      }
      this.selectPlaceById(pid, false);
    } else if (msgType === 'background') {
      this.selectedPlace = undefined;
      this.showPlaceSheet = false;
    }
  }

  private applyPendingRouteParam(): void {
    if (this.pendingRouteApplied || this.pendingParam === undefined || this.mapData.places.length === 0) {
      return;
    }
    const param = this.pendingParam;
    this.pendingRouteApplied = true;
    let matched: ShuYoCampusMapPlace | undefined = undefined;
    if (param.placeId !== undefined && param.placeId.length > 0) {
      for (let i = 0; i < this.mapData.places.length; i++) {
        if (this.mapData.places[i].id === param.placeId) {
          matched = this.mapData.places[i];
          break;
        }
      }
    }
    if (matched === undefined && param.queryLocation !== undefined && param.queryLocation.trim().length > 0) {
      matched = ShuYoSignageHelpers.matchMapPlace(
        this.mapData.places,
        param.queryLocation,
        param.campusHint ?? ''
      );
    }
    if (matched !== undefined) {
      this.selectedCampusId = matched.campusId;
      this.selectedPlace = matched;
      this.showPlaceList = false;
      this.showPlaceSheet = true;
      if (this.webReady) {
        this.syncCampusToWeb(true);
      }
      return;
    }
    if (param.queryLocation !== undefined && param.queryLocation.trim().length > 0) {
      const campusId = ShuYoSignageHelpers.resolveCampusId(param.queryLocation, param.campusHint ?? '');
      this.selectedCampusId = campusId;
      this.searchQuery = param.queryLocation.trim();
      this.showPlaceList = true;
    }
  }

  private getCurrentCampus(): ShuYoCampusInfo | undefined {
    for (let i = 0; i < this.mapData.campuses.length; i++) {
      if (this.mapData.campuses[i].id === this.selectedCampusId) {
        return this.mapData.campuses[i];
      }
    }
    return this.mapData.campuses.length > 0 ? this.mapData.campuses[0] : undefined;
  }

  @Computed
  get currentCampusTransit(): ShuYoCampusTransitMeta {
    return ShuYoSignageHelpers.campusTransitMeta(this.selectedCampusId);
  }

  @Computed
  get filteredPlaces(): ShuYoCampusMapPlace[] {
    return CampusMapService.searchPlaces(this.mapData.places, this.selectedCampusId, this.searchQuery);
  }

  private selectPlaceById(placeId: string, focusOnMap: boolean): void {
    for (let i = 0; i < this.mapData.places.length; i++) {
      if (this.mapData.places[i].id === placeId) {
        this.selectedPlace = this.mapData.places[i];
        this.showPlaceSheet = true;
        this.showPlaceList = false;
        this.syncUpdateToWeb(focusOnMap);
        return;
      }
    }
  }

  private syncCampusToWeb(focusPlace: boolean): void {
    if (!this.webReady) {
      return;
    }
    const campus = this.getCurrentCampus();
    if (campus === undefined) {
      return;
    }
    if (this.loadedCampusInWeb !== campus.id) {
      const svgText = CampusMapService.readCampusSvg(campus.assetPath);
      const campusPlaces: ShuYoMapCanvasPlacePayload[] = [];
      for (let i = 0; i < this.mapData.places.length; i++) {
        const p = this.mapData.places[i];
        if (p.campusId !== campus.id) {
          continue;
        }
        if (p.hasPoint) {
          campusPlaces.push({
            id: p.id,
            featureIds: p.featureIds,
            point: { x: p.pointX, y: p.pointY }
          });
        } else {
          campusPlaces.push({
            id: p.id,
            featureIds: p.featureIds
          });
        }
      }
      const loadPayload: ShuYoMapCanvasLoadPayload = {
        campusId: campus.id,
        svg: svgText,
        viewBox: campus.viewBox,
        initialView: campus.initialView,
        backgroundColor: campus.backgroundColor,
        debug: false,
        places: campusPlaces,
        bottomInset: 0,
        cachedGestures: true,
        active: true
      };
      try {
        const encoded = CampusMapPage.serializeForWebJs(loadPayload);
        this.webController.runJavaScript(`window.campusMap.load(${encoded});`);
      } catch (_err) {
        // Ignore if webview not yet attached
      }
      this.loadedCampusInWeb = campus.id;
    }
    this.syncUpdateToWeb(focusPlace);
  }

  private computeLocationOverlayForCurrentCampus(): ShuYoMapLocationPoint | undefined {
    if (!this.hasDeviceLocation) {
      return undefined;
    }
    const campus = this.getCurrentCampus();
    if (campus === undefined) {
      return undefined;
    }
    return CampusMapService.projectWgs84ToCampus(
      campus,
      this.lastWgsLng,
      this.lastWgsLat,
      this.lastAccuracyMeters
    );
  }

  private ensureWatchingLocation(): void {
    if (this.watchCallback !== undefined) {
      return;
    }
    const cb = (loc: geoLocationManager.Location): void => {
      this.hasDeviceLocation = true;
      this.lastWgsLng = loc.longitude;
      this.lastWgsLat = loc.latitude;
      this.lastAccuracyMeters = loc.accuracy;
      this.syncUpdateToWeb(false);
    };
    if (CampusLocationService.startWatching(cb)) {
      this.watchCallback = cb;
    }
  }

  private async locateUserOnCampus(): Promise<void> {
    if (this.isLocating) {
      return;
    }
    this.isLocating = true;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const res = await CampusLocationService.locateOnce(ctx);
      if (!res.ok) {
        this.getUIContext().getPromptAction().showToast({ message: res.message });
        return;
      }
      this.hasDeviceLocation = true;
      this.lastWgsLng = res.longitude;
      this.lastWgsLat = res.latitude;
      this.lastAccuracyMeters = res.accuracy;
      this.ensureWatchingLocation();

      const matchedCampus = CampusMapService.findCampusAtWgs84(
        this.mapData.campuses,
        res.longitude,
        res.latitude
      );
      if (matchedCampus === undefined) {
        this.syncUpdateToWeb(false);
        this.getUIContext().getPromptAction().showToast({
          message: '当前位置不在宝山/延长/嘉定校区范围内'
        });
        return;
      }

      if (matchedCampus.id !== this.selectedCampusId) {
        this.selectedCampusId = matchedCampus.id;
        this.selectedPlace = undefined;
        this.showPlaceSheet = false;
        this.syncCampusToWeb(false);
      }
      const projected = CampusMapService.projectWgs84ToCampus(
        matchedCampus,
        res.longitude,
        res.latitude,
        res.accuracy
      );
      if (projected !== undefined) {
        this.syncUpdateToWeb(true, { x: projected.x, y: projected.y });
      }
      const toastMsg = res.message.length > 0 ? res.message : `已定位到${matchedCampus.name}`;
      this.getUIContext().getPromptAction().showToast({ message: toastMsg });
    } finally {
      this.isLocating = false;
    }
  }

  private syncUpdateToWeb(focusPlace: boolean, focusPoint?: ShuYoMapPoint): void {
    if (!this.webReady) {
      return;
    }
    const locOverlay = this.computeLocationOverlayForCurrentCampus();
    const updatePayload: ShuYoMapCanvasUpdatePayload = {
      selectedId: this.selectedPlace !== undefined ? this.selectedPlace.id : '',
      accent: this.currentCampusTransit.lineColor,
      bottomInset: 0,
      focus: focusPlace,
      focusPoint: focusPoint,
      location: locOverlay,
      active: true
    };
    try {
      const encoded = CampusMapPage.serializeForWebJs(updatePayload);
      this.webController.runJavaScript(`window.campusMap.update(${encoded});`);
    } catch (_err) {
      // Ignore if webview not yet attached
    }
  }

  private getCampusBtnBg(id: string): string {
    return this.selectedCampusId === id ? ShuYoSignageHelpers.campusBadgeColor(id) : this.store.colors.surface;
  }

  private getCampusBtnText(id: string): string {
    return this.selectedCampusId === id ? '#FFFFFF' : this.store.colors.textSecondary;
  }

  @Builder
  private placeSheetBuilder() {
    Scroll() {
      Column({ space: 12 }) {
        if (this.selectedPlace !== undefined) {
          // 校区上海地铁线路顶梁色条
          Row()
            .width('100%')
            .height(3)
            .borderRadius(1.5)
            .backgroundColor(ShuYoSignageHelpers.campusBadgeColor(this.selectedPlace.campusId))

          // 莫斯科数字灯箱风楼宇详情头部
          Row({ space: 10 }) {
            ShuYoLineCircleBadge({
              label: ShuYoSignageHelpers.campusTransitMeta(this.selectedPlace.campusId).lineCode,
              badgeColor: ShuYoSignageHelpers.campusBadgeColor(this.selectedPlace.campusId),
              diameter: 28
            })
            Column({ space: 2 }) {
              Text(this.selectedPlace.name)
                .fontSize(21)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.store.colors.textPrimary)
              if (this.selectedPlace.address.length > 0) {
                Text(this.selectedPlace.address)
                  .fontSize(12)
                  .fontColor(this.store.colors.textTertiary)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            if (this.selectedPlace.kind.length > 0) {
              ShuYoRoomBoxBadge({
                text: this.selectedPlace.kind,
                sizeMode: 'normal',
                accentStripeColor: ShuYoSignageHelpers.campusBadgeColor(this.selectedPlace.campusId)
              })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          // 轨交接驳元数据行
          Row({ space: 8 }) {
            Text('轨交接驳')
              .width(78)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.colors.textTertiary)
            Row({ space: 6 }) {
              ShuYoLineCircleBadge({
                label: ShuYoSignageHelpers.campusTransitMeta(this.selectedPlace.campusId).lineCode,
                badgeColor: ShuYoSignageHelpers.campusBadgeColor(this.selectedPlace.campusId),
                diameter: 16
              })
              Text(`${ShuYoSignageHelpers.campusTransitMeta(this.selectedPlace.campusId).lineLabel}（${ShuYoSignageHelpers.campusTransitMeta(this.selectedPlace.campusId).stationsText}）`)
                .layoutWeight(1)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.colors.textPrimary)
            }
            .layoutWeight(1)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding({ top: 6, bottom: 6 })
          .border({ width: { bottom: 0.6 }, color: this.store.colors.gridLine })

          if (this.selectedPlace.description.length > 0) {
            Text(this.selectedPlace.description)
              .fontSize(13.5)
              .lineHeight(20)
              .fontColor(this.store.colors.textSecondary)
              .width('100%')
          }
          ForEach(this.selectedPlace.facts, (fact: ShuYoMapFact, idx: number) => {
            Row({ space: 8 }) {
              Text(fact.factLabel)
                .width(78)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.colors.textTertiary)
              Text(fact.factValue)
                .layoutWeight(1)
                .fontSize(13)
                .fontColor(this.store.colors.textPrimary)
            }
            .width('100%')
            .padding({ top: 6, bottom: 6 })
            .border({ width: { bottom: 0.6 }, color: this.store.colors.gridLine })
          }, (fact: ShuYoMapFact, idx: number): string => `fact-${idx}`)
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 28 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .backgroundColor(this.store.colors.surface)
  }

  build() {
    NavDestination() {
      Column({ space: 8 }) {
        ShuYoTopBar({
          headerTitle: '校园地图',
          subtitleText: `${this.currentCampusTransit.lineTag} · ${this.currentCampusTransit.stationsText}`,
          lineColor: this.currentCampusTransit.lineColor,
          iconKind: 'map',
          showBack: true,
          rightLabel: this.showPlaceList ? '看地图' : '地点列表',
          rightSymbolName: '',
          onBackTap: () => {
            this.navStack.pop();
          },
          onRightTap: () => {
            this.showPlaceList = !this.showPlaceList;
          }
        })

        // 上海地铁 7/1/11 号线校区切换条
        Row({ space: 8 }) {
          ForEach(this.mapData.campuses, (campus: ShuYoCampusInfo, idx: number) => {
            Button() {
              Row({ space: 6 }) {
                ShuYoLineCircleBadge({
                  label: ShuYoSignageHelpers.campusTransitMeta(campus.id).lineCode,
                  badgeColor: this.selectedCampusId === campus.id
                    ? '#FFFFFF'
                    : ShuYoSignageHelpers.campusBadgeColor(campus.id),
                  textColor: this.selectedCampusId === campus.id
                    ? ShuYoSignageHelpers.campusBadgeColor(campus.id)
                    : '#FFFFFF',
                  diameter: 19
                })
                Text(campus.name)
                  .fontSize(12)
                  .fontWeight(this.selectedCampusId === campus.id ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.getCampusBtnText(campus.id))
                  .maxLines(1)
              }
            }
            .layoutWeight(1)
            .height(34)
            .backgroundColor(this.getCampusBtnBg(campus.id))
            .borderRadius(8)
            .border({ width: 0.8, color: this.selectedCampusId === campus.id ? Color.Transparent : this.store.colors.gridLine })
            .onClick(() => {
              this.selectedCampusId = campus.id;
              this.selectedPlace = undefined;
              this.showPlaceSheet = false;
              this.syncCampusToWeb(false);
            })
          }, (campus: ShuYoCampusInfo, idx: number): string => `map-cmp-${campus.id}-${this.selectedCampusId}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        // 轨交接驳灯箱带（Metro Access Strip）
        Row() {
          Row({ space: 8 }) {
            Column()
              .width(3)
              .height(16)
              .borderRadius(1.5)
              .backgroundColor(this.currentCampusTransit.lineColor)
            ShuYoLineCircleBadge({
              label: this.currentCampusTransit.lineCode,
              badgeColor: this.currentCampusTransit.lineColor,
              diameter: 18
            })
            Text(`${this.currentCampusTransit.lineLabel} · ${this.currentCampusTransit.stationsText}`)
              .fontSize(11.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.store.colors.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text(`${this.filteredPlaces.length} 处地标`)
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.store.colors.textTertiary)
              .fontFeature('"tnum" 1')
              .flexShrink(0)
          }
          .width('100%')
          .height(30)
          .padding({ left: 8, right: 10 })
          .borderRadius(7)
          .backgroundColor(this.store.colors.surface)
          .border({ width: 0.8, color: this.store.colors.gridLine })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        // Search box
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(16)
            .minFontScale(1)
            .constraintSize({ minWidth: 16, minHeight: 16 })
            .flexShrink(0)
            .fontColor([this.store.colors.textMuted])
          TextInput({ placeholder: '搜索教学楼、食堂、图书馆、校门...', text: this.searchQuery })
            .layoutWeight(1)
            .height(36)
            .backgroundColor(Color.Transparent)
            .fontColor(this.store.colors.textPrimary)
            .fontSize(13)
            .onChange((val: string) => {
              this.searchQuery = val;
              if (val.trim().length > 0) {
                this.showPlaceList = true;
              }
            })
          if (this.searchQuery.length > 0) {
            Row() {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(16)
                .minFontScale(1)
                .constraintSize({ minWidth: 16, minHeight: 16 })
                .flexShrink(0)
                .fontColor([this.store.colors.textMuted])
            }
            .padding(6)
            .onClick(() => {
              this.searchQuery = '';
              this.showPlaceList = false;
            })
          }
        }
        .height(42)
        .padding({ left: 12, right: 12 })
        .margin({ left: 16, right: 16 })
        .borderRadius(12)
        .backgroundColor(this.store.colors.surface)
        .border({ width: 1, color: this.store.colors.border })

        Stack({ alignContent: Alignment.BottomEnd }) {
          Web({ src: $rawfile('campus_map/canvas.html'), controller: this.webController })
            .javaScriptAccess(true)
            .domStorageAccess(false)
            .fileAccess(false)
            .imageAccess(true)
            .onlineImageAccess(false)
            .geolocationAccess(false)
            .mixedMode(MixedMode.None)
            .javaScriptProxy({
              object: this.mapBridge,
              name: 'ShuyoMap',
              methodList: ['postMessage'],
              controller: this.webController
            })
            .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
              const reqUrl = event.data.getRequestUrl().trim();
              if (reqUrl === 'about:blank' || reqUrl === 'resource://rawfile/campus_map/canvas.html') {
                return false;
              }
              return true;
            })
            .onPageEnd(() => {
              this.syncCampusToWeb(false);
            })
            .width('100%')
            .height('100%')

          if (!this.showPlaceList) {
            Button() {
              Row({ space: 6 }) {
                if (this.isLocating) {
                  LoadingProgress()
                    .width(16)
                    .height(16)
                    .color(this.store.colors.onAccent)
                } else {
                  SymbolGlyph($r('sys.symbol.map'))
                    .fontSize(16)
                    .minFontScale(1)
                    .constraintSize({ minWidth: 16, minHeight: 16 })
                    .flexShrink(0)
                    .fontColor([this.hasDeviceLocation ? '#FFFFFF' : this.currentCampusTransit.lineColor])
                }
                Text(this.isLocating ? '定位中' : '定位')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(
                    this.isLocating || this.hasDeviceLocation
                      ? '#FFFFFF'
                      : this.store.colors.textPrimary
                  )
              }
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            }
            .height(38)
            .borderRadius(19)
            .backgroundColor(
              this.isLocating || this.hasDeviceLocation
                ? this.currentCampusTransit.lineColor
                : this.store.colors.surface
            )
            .border({
              width: 1,
              color: this.hasDeviceLocation ? this.currentCampusTransit.lineColor : this.store.colors.borderStrong
            })
            .shadow({ radius: 10, color: '#26000000', offsetX: 0, offsetY: 3 })
            .margin({ right: 16, bottom: 22 })
            .onClick(() => {
              this.locateUserOnCampus();
            })
          }

          if (this.showPlaceList) {
            List({ space: 8 }) {
              Repeat<ShuYoCampusMapPlace>(this.filteredPlaces)
                .each((ri: RepeatItem<ShuYoCampusMapPlace>) => {
                  ListItem() {
                    Row({ space: 10 }) {
                      Column()
                        .width(3.5)
                        .height(28)
                        .borderRadius(2)
                        .backgroundColor(ShuYoSignageHelpers.buildingTransitColor(ri.item.name, ri.item.campusId))
                        .flexShrink(0)

                      Column({ space: 2 }) {
                        Text(ri.item.name)
                          .fontSize(15)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.store.colors.textPrimary)
                        Text(`${ri.item.kind} · ${ri.item.address}`)
                          .fontSize(12)
                          .fontColor(this.store.colors.textTertiary)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      Text('定位')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.currentCampusTransit.lineColor)
                    }
                    .width('100%')
                    .padding(12)
                    .borderRadius(12)
                    .backgroundColor(this.store.colors.surface)
                    .border({ width: 1, color: this.store.colors.border })
                    .onClick(() => {
                      this.selectPlaceById(ri.item.id, true);
                    })
                  }
                })
                .key((place: ShuYoCampusMapPlace): string => place.id)
                .virtualScroll({ totalCount: this.filteredPlaces.length })
            }
            .cachedCount(6)
            .width('100%')
            .height('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 16 })
            .backgroundColor(this.store.colors.background)
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.store.colors.background)
      .bindSheet($$this.showPlaceSheet, this.placeSheetBuilder(), {
        height: SheetSize.MEDIUM,
        preferType: this.win.preferredSheetType,
        dragBar: true,
        showClose: true
      })
    }
    .hideTitleBar(true)
    .onHidden(() => {
      if (this.watchCallback !== undefined) {
        this.wasWatchingBeforeHide = true;
        CampusLocationService.stopWatching(this.watchCallback);
        this.watchCallback = undefined;
      }
    })
    .onShown(() => {
      if (this.wasWatchingBeforeHide) {
        this.wasWatchingBeforeHide = false;
        this.ensureWatchingLocation();
      }
    })
    .onReady((ctx: NavDestinationContext) => {
      this.navStack = ctx.pathStack;
      const rawParam = ctx.pathInfo.param as ShuYoCampusMapParam | undefined;
      if (rawParam !== undefined &&
        ((rawParam.placeId !== undefined && rawParam.placeId.length > 0) ||
          (rawParam.queryLocation !== undefined && rawParam.queryLocation.trim().length > 0))) {
        this.pendingParam = rawParam;
        this.pendingRouteApplied = false;
        this.applyPendingRouteParam();
      }
    })
  }
}
