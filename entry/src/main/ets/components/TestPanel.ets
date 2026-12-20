// TestPanel.ets
// 【临时验收入口】在应用内直接运行 entry/src/test 下的测试用例与测试数据夹具，
// 方便在没有接测试框架/IDE 单测环境时也能在设备上执行自检。
// 正式发布前应整体移除本面板、Index 中的菜单项与对 ../../../test 的导入。

import { t } from '../model/I18nService';
import { TestSuite, TestRunSummary, TestCaseResult } from '../../../test/TestSuite';
import { Theme } from './Theme';
import { showToast } from './SafeUi';

@Component
export struct TestPanel {
  @StorageProp('flownote_lang') language: string = 'zh-CN';
  @State running: boolean = false;
  @State hasRun: boolean = false;
  @State total: number = 0;
  @State passed: number = 0;
  @State failed: number = 0;
  @State results: TestCaseResult[] = [];

  private async runTests(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    try {
      const summary: TestRunSummary = await TestSuite.runAll();
      this.total = summary.total;
      this.passed = summary.passed;
      this.failed = summary.failed;
      this.results = summary.results;
      this.hasRun = true;
      showToast(this.getUIContext(), {
        message: summary.failed === 0
          ? t('全部测试通过（共 {0} 项）', summary.total.toString())
          : t('存在失败测试（共 {0} 项，失败 {1} 项）', summary.total.toString(), summary.failed.toString()),
        duration: 2000
      });
    } catch (error) {
      this.hasRun = true;
      this.failed = 1;
      this.results = [{
        name: t('测试运行异常'),
        passed: false,
        message: String(error)
      }];
    } finally {
      this.running = false;
    }
  }

  build() {
    Scroll() {
      Column() {
        Text(t("测试入口（临时）"))
          .fontSize(Theme.FS_H2)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.TEXT)
          .width('100%')
          .margin({ bottom: 4 })

        Text(t("临时验收入口，正式发布前请移除。测试仅使用内存夹具，不会修改你的笔记与设置。"))
          .fontSize(Theme.FS_SMALL)
          .fontColor(Theme.TEXT_SECONDARY)
          .width('100%')
          .margin({ bottom: Theme.SP_MD })

        Button(this.running
          ? t("测试运行中…")
          : (this.hasRun ? t("再次运行") : t("运行全部测试")))
          .width('100%')
          .height(44)
          .enabled(!this.running)
          .margin({ bottom: Theme.SP_MD })
          .onClick(() => {
            this.runTests();
          })

        if (this.hasRun) {
          Text(t("共 {0} 项，通过 {1}，失败 {2}",
            this.total.toString(), this.passed.toString(), this.failed.toString()))
            .fontSize(Theme.FS_BODY)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.failed === 0 ? Theme.PRIMARY : Theme.DANGER)
            .width('100%')
            .margin({ bottom: Theme.SP_SM })

          ForEach(this.results, (item: TestCaseResult, index: number) => {
            Column() {
              Row() {
                Text(item.passed ? t("通过") : t("失败"))
                  .fontSize(Theme.FS_SMALL)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(item.passed ? Theme.PRIMARY : Theme.DANGER)
                  .width(52)
                Text(item.name)
                  .fontSize(Theme.FS_BODY)
                  .fontColor(Theme.TEXT)
                  .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)

              if (!item.passed) {
                Text(item.message)
                  .fontSize(Theme.FS_SMALL)
                  .fontColor(Theme.DANGER)
                  .width('100%')
                  .margin({ top: 4 })
              }
            }
            .width('100%')
            .padding({ top: 8, bottom: 8 })
            .border({ width: { bottom: 1 }, color: Theme.DIVIDER })
          }, (item: TestCaseResult, index: number) => item.name + index.toString())
        }
      }
      .width('100%')
      .padding(Theme.SP_LG)
    }
    .width('100%')
    .height('100%')
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
  }
}
