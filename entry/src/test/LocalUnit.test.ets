// LocalUnit.test.ets
// HarmonyOS 本地单元测试入口（@ohos/hypium）。复用应用内测试入口使用的同一套用例与数据夹具。
import { describe, it, expect } from '@ohos/hypium';
import { TestSuite } from './TestSuite';

export default function localUnitTest() {
  describe('FlowNoteCoreTestSuite', () => {
    for (const name of TestSuite.caseNames()) {
      it(name, 0, async () => {
        const message: string = await TestSuite.runCase(name);
        expect(message).assertEqual('');
      });
    }
  });
}
