import { StudySession, NoteItem, NoteSource, StudyScene } from "@bundle:com.flownote.learning/entry/ets/model/DataModels";
export class SeedData {
    // 取「今天 hour:minute」的绝对时间戳，让演示会话落在不同学习时段，
    // 从而验证画像维度 6。只用 Date 的单参数构造与 getXXX，兼容 ArkTS 严格模式。
    private static todayAt(hour: number, minute: number): number {
        const now: number = Date.now();
        const d: Date = new Date(now);
        const passed: number = d.getHours() * 3600000 + d.getMinutes() * 60000 +
            d.getSeconds() * 1000 + d.getMilliseconds();
        return now - passed + hour * 3600000 + minute * 60000;
    }
    // 统一构造：预置术语标签，保证无真机时知识点维度仍有可验证的数据
    private static make(id: string, text: string, source: NoteSource, ref: string, timestamp: number, confidence: number, tags: string): NoteItem {
        const note = new NoteItem(id, text, source, ref, timestamp, confidence);
        note.tags = tags;
        // NoteItem 构造函数在 confidence < 0.75 时自动置为 VerifyState.DOUBT（待确认）
        return note;
    }
    static createDemoSessions(): StudySession[] {
        const list: StudySession[] = [];
        // ===== 会话 A：数据结构 · 二叉树（课堂内 / 上午 09:00）=====
        const a = new StudySession('test-session-A', '【测试数据集】A 数据结构·二叉树（课堂）', '数据结构', SeedData.todayAt(9, 0), '手机');
        a.scene = StudyScene.IN_CLASS;
        a.notes.push(SeedData.make('A1', '二叉树的遍历分为前序、中序、后序三种，前序遍历先访问根节点再递归左右子树。', NoteSource.AUDIO, '录音 00:12', 12000, 0.95, '二叉树;前序遍历;递归'));
        a.notes.push(SeedData.make('A2', '中序遍历：左子树 → 根节点 → 右子树；对二叉搜索树可得到有序序列。', NoteSource.OCR, '板书 #2', 45000, 0.91, '二叉树;中序遍历;二叉搜索树'));
        a.notes.push(SeedData.make('A3', '层序遍历用队列实现，好像是每次把左右孩子一起入队……', NoteSource.OCR, '板书 #3', 98000, 0.68, '二叉树;层序遍历;队列'));
        a.notes.push(SeedData.make('A4', '注意：递归遍历要写好终止条件，否则栈会溢出。', NoteSource.HANDWRITING, '手写批注 1', 156000, 0.93, '二叉树;递归;栈'));
        // 幻觉陷阱：定义干净、无歧义，模型不应硬编疑点；任何疑点 quote 必须是原文连续子串
        a.notes.push(SeedData.make('A5', '二叉树是每个节点最多有两个子节点的树结构，根节点没有父节点。', NoteSource.OCR, '板书 #4', 210000, 0.97, '二叉树;根节点'));
        list.push(a);
        // ===== 会话 B：数据结构 · 动态规划（课下 / 晚上 20:00）=====
        const b = new StudySession('test-session-B', '【测试数据集】B 数据结构·动态规划（课下）', '数据结构', SeedData.todayAt(20, 0), '手机');
        b.scene = StudyScene.AFTER_CLASS;
        b.notes.push(SeedData.make('B1', '动态规划的核心是状态定义与状态转移方程，重叠子问题用备忘录避免重复计算。', NoteSource.AUDIO, '录音 00:20', 20000, 0.94, '动态规划;状态转移;备忘录'));
        b.notes.push(SeedData.make('B2', '背包问题好像是二维 dp，大概要倒序遍历容量……不太确定。', NoteSource.HANDWRITING, '手写批注 2', 76000, 0.62, '动态规划;背包问题'));
        b.notes.push(SeedData.make('B3', '最长公共子序列的状态 dp[i][j] 表示前 i 个与前 j 个字符的 LCS 长度。', NoteSource.OCR, '板书 #1', 132000, 0.90, '动态规划;最长公共子序列'));
        // 已修正留痕：验证「曾修正」维度与修正历史的可查看性
        const b4 = SeedData.make('B4', '斐波那契数列用滚动数组可以把空间压到 O(n)。', NoteSource.AUDIO, '录音 03:10', 190000, 0.96, '动态规划;滚动数组');
        b4.applyCorrection('斐波那契数列用滚动数组可以把空间压到 O(1)，不是 O(n)。');
        b4.confidence = 1;
        b.notes.push(b4);
        list.push(b);
        // ===== 会话 C：机器学习导论 · 梯度下降（课堂内 / 下午 14:00）=====
        const c = new StudySession('test-session-C', '【测试数据集】C 机器学习·梯度下降（课堂）', '机器学习导论', SeedData.todayAt(14, 0), '手机');
        c.scene = StudyScene.IN_CLASS;
        c.notes.push(SeedData.make('C1', '梯度下降沿损失函数负梯度方向更新参数，学习率太大容易震荡，太小收敛慢。', NoteSource.AUDIO, '录音 00:35', 35000, 0.95, '梯度下降;损失函数;学习率'));
        c.notes.push(SeedData.make('C2', '批量梯度下降用全部样本，小批量梯度下降每次取一个 batch，是工程里的常用折中。', NoteSource.OCR, '板书 #2', 88000, 0.89, '梯度下降;小批量梯度下降'));
        // 疑点发现主用例：含「学习率越大收敛越快」的错误认知 + 多个不确定词，
        // 云端应指出该表述不严谨，且 quote 必须能在原文逐字定位
        c.notes.push(SeedData.make('C3', '学习率好像越大收敛越快，可能也不一定，这个我不太确定。', NoteSource.HANDWRITING, '手写批注 3', 145000, 0.58, '梯度下降;学习率'));
        list.push(c);
        // ===== 会话 D：机器学习导论 · 论文研读（课下 / 晚上 20:40）=====
        const d = new StudySession('test-session-D', '【测试数据集】D 机器学习·论文研读（课下）', '机器学习导论', SeedData.todayAt(20, 40), '手机');
        d.scene = StudyScene.AFTER_CLASS;
        d.notes.push(SeedData.make('D1', 'Attention Is All You Need 里用多头注意力替代循环结构，位置编码用来保留序列顺序信息。', NoteSource.OCR, '板书 #1', 30000, 0.90, '注意力机制;位置编码'));
        d.notes.push(SeedData.make('D2', '术语对照：overfitting 过拟合、regularization 正则化、gradient descent 梯度下降。', NoteSource.HANDWRITING, '手写批注 1', 96000, 0.93, '过拟合;正则化;梯度下降'));
        list.push(d);
        return list;
    }
    static createEmptySession(): StudySession {
        return new StudySession('session-' + Date.now().toString(), '未命名课堂记录', '未分类', Date.now(), '手机');
    }
}
