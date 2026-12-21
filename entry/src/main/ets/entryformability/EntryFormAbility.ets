import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PreferencesService } from '../services/PreferencesService';
import { ScheduleWidgetService } from '../services/ScheduleWidgetService';

const TAG: string = 'EntryFormAbility';
const DOMAIN: number = 0xFF00;

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    hilog.info(DOMAIN, TAG, '%{public}s', 'onAddForm schedule_widget');
    // 扩展进程读取前先清除缓存，确保拿到主进程最新落盘数据
    PreferencesService.reload(this.context);
    let formId = '';
    let dimension = 3; // 默认 2*4
    if (want.parameters !== undefined) {
      const rawId = want.parameters[formInfo.FormParam.IDENTITY_KEY];
      if (rawId !== undefined) {
        formId = String(rawId);
      }
      const rawDim = want.parameters[formInfo.FormParam.DIMENSION_KEY];
      const parsedDim = Number(rawDim);
      if (Number.isFinite(parsedDim) && parsedDim > 0) {
        dimension = parsedDim;
      }
    }
    if (formId.length > 0) {
      ScheduleWidgetService.saveFormDimension(this.context, formId, dimension);
    }
    return ScheduleWidgetService.buildFormBindingDataFromPrefs(dimension);
  }

  onUpdateForm(formId: string): void {
    hilog.info(DOMAIN, TAG, 'onUpdateForm formId=%{public}s', formId);
    PreferencesService.reload(this.context);
    const dimension = ScheduleWidgetService.getFormDimension(this.context, formId, 3);
    const data = ScheduleWidgetService.buildFormBindingDataFromPrefs(dimension);
    formProvider.updateForm(formId, data).catch((err: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'updateForm failed: %{public}d %{public}s', err.code, err.message);
    });
  }

  onFormEvent(formId: string, message: string): void {
    hilog.info(DOMAIN, TAG, 'onFormEvent formId=%{public}s message=%{public}s', formId, message);
    this.onUpdateForm(formId);
  }

  onRemoveForm(formId: string): void {
    hilog.info(DOMAIN, TAG, 'onRemoveForm formId=%{public}s', formId);
    PreferencesService.reload(this.context);
    ScheduleWidgetService.removeFormDimension(this.context, formId);
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
