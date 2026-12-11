// ============================================================================
//  UndeadSlayer.m — 《亡灵杀手：夏侯惇》(Undead Slayer, NHN 2013 三国 ARPG)
//  原生 Objective-C + SpriteKit 单文件实现（参考原版反编译骨架复刻玩法）:
//    · DB_Stage 约 90 关主线关卡链, 每 5 关一个 BOSS 关
//    · 技能状态效果: 灼烧Burn(DoT) / 冰冻Freeze(减速) / 震荡Shock(眩晕+击退)
//      / 穿刺Pierce(破甲易伤) / 治疗Heal / 石化Petrify(定身) / 横扫AoE
//    · 装备三槽位(武器/护甲/佩符)打造与强化, 消耗金币与材料
//    · NSUserDefaults + NSJSONSerialization 本地存档 (DataSave)
//    · 极限模式: 通关第 10 关后解锁 — 敌人更强, 奖励翻倍
//  纯代码绘制 (SKShapeNode/SKLabelNode), 无图片/网络/HTML/JS 资源。
//
//  编译 (arm64 真机二进制):
//  clang -target arm64-apple-ios13.0 -isysroot <SDK> -fobjc-arc -fuse-ld=lld \
//        -Wall -framework UIKit -framework SpriteKit -framework Foundation \
//        -framework CoreGraphics -o UndeadSlayer UndeadSlayer.m
// ============================================================================

#import <UIKit/UIKit.h>
#import <SpriteKit/SpriteKit.h>
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <math.h>
#import <stdlib.h>

#pragma mark - 全局常量 (数值集中配置)

static NSString *const kUSSaveKey = @"US_DataSave_v1";

static const NSInteger kTotalStages   = 90;   // 原版 DB_Stage 约 90 关
static const NSInteger kBossStageStep = 5;    // 每 5 关一个 BOSS 关
static const NSInteger kExtremeUnlock = 10;   // 通关第 10 关(2号BOSS)后解锁极限模式
static const NSInteger kEquipMaxLevel = 10;   // 装备强化上限 +10

// ---- 玩家基础数值 ----
static const double kBaseHP           = 280.0;
static const double kHPPerLevel       = 45.0;
static const double kBaseAtk          = 26.0;
static const double kAtkPerLevel      = 7.0;
static const double kBaseDef          = 4.0;
static const double kDefPerLevel      = 2.0;
static const double kPlayerSpeed      = 250.0;
static const double kPlayerAttackRange = 95.0;
static const double kPlayerAttackCd    = 0.75;

// ---- 场地边界 (留出 HUD / 技能栏空间) ----
static const double kArenaTopMargin    = 84.0;
static const double kArenaBottomMargin = 132.0;
static const double kArenaSideMargin   = 26.0;

#pragma mark - 敌人定义

typedef NS_ENUM(NSInteger, USEnemyType) {
    USEnemyWraith = 0,   // 怨灵 (近战, 快速)
    USEnemySoldier,      // 鬼兵 (近战, 均衡)
    USEnemyArcher,       // 箭魂 (远程)
    USEnemyElite,        // 精英·亡灵武将
    USEnemyBoss,         // BOSS·亡灵军团
    USEnemyTypeCount
};

typedef struct {
    NSString *name;
    double hp, atk, def, speed, range, atkCd, radius, exp, gold;
} USEnemyDef;

static const USEnemyDef kEnemyDefs[USEnemyTypeCount] = {
    // name             hp   atk def speed range atkCd radius exp  gold
    {@"怨灵",           46,  8,   1,  108,  42,  1.2,  16,  14,   7},
    {@"鬼兵",           64,  9,   2,   90,  46,  1.3,  17,  16,   8},
    {@"箭魂",           40, 10,   1,   96, 250,  2.2,  15,  18,   9},
    {@"精英·亡灵武将", 175, 16,   6,   82,  50,  1.5,  22,  48,  26},
    {@"亡灵军团",      950, 26,   8,   72,  58,  1.6,  34, 260, 140},
};

// 18 位 BOSS (第 5/10/.../90 关), 循环取用
static NSArray<NSString *> *USBossNameList(void) {
    return @[@"张梁", @"程远志", @"邓茂", @"张宝", @"张角",
             @"华雄", @"胡轸", @"李傕", @"郭汜", @"徐荣",
             @"魔化·典韦", @"魔化·许褚", @"魔化·曹仁", @"魔化·张辽",
             @"魔化·赵云", @"魔化·关羽", @"魔化·曹操", @"魔神·吕布"];
}

#pragma mark - 技能定义

typedef NS_ENUM(NSInteger, USSkill) {
    USSkillSweep = 0,    // 横扫 AoE
    USSkillBurn,         // 灼烧 DoT
    USSkillHeal,         // 治疗
    USSkillFreeze,       // 冰冻 减速
    USSkillShock,        // 震荡 眩晕+击退
    USSkillPierce,       // 穿刺 破甲易伤
    USSkillPetrify,      // 石化 定身
    USSkillCount
};

typedef struct {
    NSString *name;
    NSString *desc;
    NSInteger unlockLevel;
    double cooldown;
} USSkillDef;

// 底部技能栏顺序 = 数字键 1..7
static const USSkillDef kSkillDefs[USSkillCount] = {
    {@"横扫", @"挥砍周身敌人 (160%攻击)", 1,  4.0},
    {@"灼烧", @"灼烧区域敌人 (持续伤害)", 2,  8.0},
    {@"治疗", @"恢复大量生命",           3, 16.0},
    {@"冰冻", @"冰冻区域敌人 (减速65%)",  4, 12.0},
    {@"震荡", @"震荡眩晕并击退敌人",       6, 10.0},
    {@"穿刺", @"穿刺直线敌人并破甲易伤",   8,  9.0},
    {@"石化", @"石化最近敌人 (定身)",     10, 18.0},
};

static UIColor *USSkillColor(NSInteger skill) {
    switch (skill) {
        case USSkillSweep:   return [UIColor colorWithRed:0.85 green:0.75 blue:0.35 alpha:1.0];
        case USSkillBurn:    return [UIColor colorWithRed:1.00 green:0.45 blue:0.10 alpha:1.0];
        case USSkillHeal:    return [UIColor colorWithRed:0.35 green:0.90 blue:0.45 alpha:1.0];
        case USSkillFreeze:  return [UIColor colorWithRed:0.40 green:0.80 blue:1.00 alpha:1.0];
        case USSkillShock:   return [UIColor colorWithRed:0.95 green:0.90 blue:0.40 alpha:1.0];
        case USSkillPierce:  return [UIColor colorWithRed:0.70 green:0.50 blue:1.00 alpha:1.0];
        case USSkillPetrify: return [UIColor colorWithRed:0.62 green:0.62 blue:0.66 alpha:1.0];
        default:             return [UIColor whiteColor];
    }
}

#pragma mark - 绘图辅助 (纯代码, 无图片)

static UIColor *USC(double r, double g, double b, double a) {
    return [UIColor colorWithRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:a];
}

static UIColor *USMix(UIColor *a, UIColor *b, double t) {
    CGFloat r1, g1, b1, a1, r2, g2, b2, a2;
    [a getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [b getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r1 + (r2 - r1) * t
                          green:g1 + (g2 - g1) * t
                           blue:b1 + (b2 - b1) * t
                          alpha:a1 + (a2 - a1) * t];
}

static SKShapeNode *USCircleNode(double radius, UIColor *fill, UIColor *stroke, double lineWidth) {
    SKShapeNode *n = [SKShapeNode node];
    n.path = CGPathCreateWithEllipseInRect(CGRectMake(-radius, -radius, radius * 2, radius * 2), NULL);
    n.fillColor = fill ?: [UIColor clearColor];
    n.strokeColor = stroke ?: [UIColor clearColor];
    n.lineWidth = lineWidth;
    return n;
}

static SKShapeNode *USRectNode(CGSize size, UIColor *fill) {
    SKShapeNode *n = [SKShapeNode node];
    n.path = CGPathCreateWithRect(CGRectMake(-size.width / 2, -size.height / 2, size.width, size.height), NULL);
    n.fillColor = fill ?: [UIColor clearColor];
    n.strokeColor = [UIColor clearColor];
    return n;
}

static SKShapeNode *USBezierNode(CGPathRef path, UIColor *fill, UIColor *stroke, double lineWidth, double alpha) {
    SKShapeNode *n = [SKShapeNode node];
    n.path = path;
    n.fillColor = fill ?: [UIColor clearColor];
    n.strokeColor = stroke ?: [UIColor clearColor];
    n.lineWidth = lineWidth;
    n.alpha = alpha;
    return n;
}

static SKLabelNode *USLabel(NSString *text, CGFloat size, UIColor *color) {
    SKLabelNode *l = [[SKLabelNode alloc] init];
    l.text = text;
    l.fontSize = size;
    l.fontColor = color;
    l.fontName = @"HelveticaNeue";
    l.horizontalAlignmentMode = SKLabelHorizontalAlignmentModeCenter;
    l.verticalAlignmentMode = SKLabelVerticalAlignmentModeCenter;
    return l;
}

static NSString *USSlotName(NSInteger slot) {
    if (slot == 0) return @"武器";
    if (slot == 1) return @"护甲";
    return @"佩符";
}

// iOS 13.4+ 运行时检查 (UIKey.characters 需要; 用版本比较避免 @available 的链接符号依赖)
static BOOL USIsAtLeastiOS134(void) {
    static NSInteger cached = -1;
    if (cached < 0) {
        NSString *v = [[UIDevice currentDevice] systemVersion];
        NSArray<NSString *> *parts = [v componentsSeparatedByString:@"."];
        NSInteger major = parts.firstObject.integerValue;
        NSInteger minor = parts.count > 1 ? parts[1].integerValue : 0;
        cached = major * 1000 + minor;
    }
    return cached >= 13 * 1000 + 4;
}

#pragma mark - 游戏状态模型 (存档 DataSave)

@interface USGameState : NSObject

@property (nonatomic) NSInteger level;
@property (nonatomic) double exp;
@property (nonatomic) NSInteger gold;
@property (nonatomic) NSInteger soulMat;    // 怨魂
@property (nonatomic) NSInteger ironMat;    // 玄铁
@property (nonatomic) NSInteger jadeMat;    // 血玉
@property (nonatomic) NSInteger weaponLvl;
@property (nonatomic) NSInteger armorLvl;
@property (nonatomic) NSInteger talismanLvl;
@property (nonatomic) NSInteger stage;         // 主线: 下一关要挑战的关卡
@property (nonatomic) NSInteger bestStage;     // 已通关的最大主线关卡
@property (nonatomic) NSInteger extremeStage;  // 极限模式进度
@property (nonatomic) BOOL extremeUnlocked;
@property (nonatomic) BOOL hasSave;

+ (instancetype)shared;
- (void)loadFromDefaults;
- (void)saveToDefaults;
- (void)resetAll;
- (void)applyDefaults;

- (double)maxHp;
- (double)atk;
- (double)def;
- (double)expNeed;
- (NSInteger)gainExp:(double)amount;   // 返回提升的级数

- (NSInteger)levelOfSlot:(NSInteger)slot;
- (void)setLevelOfSlot:(NSInteger)slot value:(NSInteger)value;
- (NSDictionary *)nextLevelCostForSlot:(NSInteger)slot;  // nil = 已满级
- (BOOL)canAfford:(NSDictionary *)cost;
- (void)spend:(NSDictionary *)cost;

@end

static USGameState *gUSGameState = nil;

@implementation USGameState

+ (instancetype)shared {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        gUSGameState = [[USGameState alloc] init];
    });
    return gUSGameState;
}

- (void)applyDefaults {
    self.level = 1;
    self.exp = 0;
    self.gold = 120;
    self.soulMat = 0;
    self.ironMat = 0;
    self.jadeMat = 0;
    self.weaponLvl = 0;
    self.armorLvl = 0;
    self.talismanLvl = 0;
    self.stage = 1;
    self.bestStage = 0;
    self.extremeStage = 0;
    self.extremeUnlocked = NO;
}

- (void)loadFromDefaults {
    NSData *data = [[NSUserDefaults standardUserDefaults] objectForKey:kUSSaveKey];
    if (!data || ![data isKindOfClass:[NSData class]]) {
        [self applyDefaults];
        self.hasSave = NO;
        return;
    }
    NSError *err = nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
    if (err || ![obj isKindOfClass:[NSDictionary class]]) {
        [self applyDefaults];
        self.hasSave = NO;
        return;
    }
    NSDictionary *d = (NSDictionary *)obj;
    self.level = [d[@"level"] integerValue] > 0 ? [d[@"level"] integerValue] : 1;
    self.exp = [d[@"exp"] doubleValue];
    self.gold = [d[@"gold"] integerValue];
    self.soulMat = [d[@"soul"] integerValue];
    self.ironMat = [d[@"iron"] integerValue];
    self.jadeMat = [d[@"jade"] integerValue];
    self.weaponLvl = [d[@"weapon"] integerValue];
    self.armorLvl = [d[@"armor"] integerValue];
    self.talismanLvl = [d[@"talisman"] integerValue];
    self.stage = [d[@"stage"] integerValue] > 0 ? [d[@"stage"] integerValue] : 1;
    self.bestStage = [d[@"best"] integerValue];
    self.extremeStage = [d[@"extStage"] integerValue];
    self.extremeUnlocked = [d[@"extUnlocked"] boolValue];
    self.hasSave = YES;
}

- (void)saveToDefaults {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"version"] = @(1);
    d[@"level"] = @(self.level);
    d[@"exp"] = @(self.exp);
    d[@"gold"] = @(self.gold);
    d[@"soul"] = @(self.soulMat);
    d[@"iron"] = @(self.ironMat);
    d[@"jade"] = @(self.jadeMat);
    d[@"weapon"] = @(self.weaponLvl);
    d[@"armor"] = @(self.armorLvl);
    d[@"talisman"] = @(self.talismanLvl);
    d[@"stage"] = @(self.stage);
    d[@"best"] = @(self.bestStage);
    d[@"extStage"] = @(self.extremeStage);
    d[@"extUnlocked"] = @(self.extremeUnlocked);
    NSData *data = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
    if (data) {
        [[NSUserDefaults standardUserDefaults] setObject:data forKey:kUSSaveKey];
        [[NSUserDefaults standardUserDefaults] synchronize];
        self.hasSave = YES;
    }
}

- (void)resetAll {
    [self applyDefaults];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kUSSaveKey];
    self.hasSave = NO;
}

- (double)maxHp {
    return kBaseHP + kHPPerLevel * (self.level - 1) + 30.0 * self.armorLvl + 40.0 * self.talismanLvl;
}

- (double)atk {
    return kBaseAtk + kAtkPerLevel * (self.level - 1) + 11.0 * self.weaponLvl + 3.0 * self.talismanLvl;
}

- (double)def {
    return kBaseDef + kDefPerLevel * (self.level - 1) + 4.0 * self.armorLvl + 1.0 * self.talismanLvl;
}

- (double)expNeed {
    return 70.0 * pow((double)self.level, 1.35);
}

- (NSInteger)gainExp:(double)amount {
    if (amount <= 0) return 0;
    self.exp += amount;
    NSInteger gained = 0;
    while (self.level < 99 && self.exp >= [self expNeed]) {
        self.exp -= [self expNeed];
        self.level += 1;
        gained += 1;
    }
    if (self.level >= 99) self.exp = MIN(self.exp, [self expNeed]);
    return gained;
}

- (NSInteger)levelOfSlot:(NSInteger)slot {
    if (slot == 0) return self.weaponLvl;
    if (slot == 1) return self.armorLvl;
    return self.talismanLvl;
}

- (void)setLevelOfSlot:(NSInteger)slot value:(NSInteger)value {
    if (slot == 0) self.weaponLvl = value;
    else if (slot == 1) self.armorLvl = value;
    else self.talismanLvl = value;
}

- (NSDictionary *)nextLevelCostForSlot:(NSInteger)slot {
    NSInteger lvl = [self levelOfSlot:slot];
    if (lvl >= kEquipMaxLevel) return nil;
    NSInteger gold = 0, iron = 0, soul = 0, jade = 0;
    if (lvl == 0) {
        // 打造 (0 → 1)
        if (slot == 0) { gold = 120; iron = 2; }
        else if (slot == 1) { gold = 150; iron = 2; soul = 2; }
        else { gold = 180; soul = 4; }
    } else {
        // 强化 (lvl → lvl+1)
        gold = 60 + 50 * lvl;
        if (slot == 2) soul = lvl; else iron = lvl;
        if (lvl >= 4) jade = 1;
    }
    return @{@"gold": @(gold), @"iron": @(iron), @"soul": @(soul), @"jade": @(jade)};
}

- (BOOL)canAfford:(NSDictionary *)cost {
    return self.gold >= [cost[@"gold"] integerValue]
        && self.ironMat >= [cost[@"iron"] integerValue]
        && self.soulMat >= [cost[@"soul"] integerValue]
        && self.jadeMat >= [cost[@"jade"] integerValue];
}

- (void)spend:(NSDictionary *)cost {
    self.gold -= [cost[@"gold"] integerValue];
    self.ironMat -= [cost[@"iron"] integerValue];
    self.soulMat -= [cost[@"soul"] integerValue];
    self.jadeMat -= [cost[@"jade"] integerValue];
}

@end

#pragma mark - 敌人节点

@interface EnemyNode : SKNode

@property (nonatomic) USEnemyType type;
@property (nonatomic, copy) NSString *titleName;
@property (nonatomic) double hp, maxHp;
@property (nonatomic) double atkStat, defStat, speedStat, rangeStat, atkCdStat;
@property (nonatomic) double radius;
@property (nonatomic) double atkTimer;
// 状态效果计时 (原版 DB 状态: Burn/Freeze/Shock/Pierce/Heal/Petrify)
@property (nonatomic) double burnUntil, burnDps, burnTickAt;
@property (nonatomic) double slowUntil, slowFactor;
@property (nonatomic) double stunUntil;
@property (nonatomic) double petrifyUntil;
@property (nonatomic) double sunderUntil;   // 穿刺破甲 → 易伤
@property (nonatomic) double flashUntil;
// 击退冲量
@property (nonatomic) double knockX, knockY;
// BOSS 专属
@property (nonatomic) double bossActionCd;
@property (nonatomic) BOOL enraged;
@property (nonatomic) BOOL charging;
@property (nonatomic) double chargeUntil;
@property (nonatomic) double chargeDirX, chargeDirY;
// 视觉
@property (nonatomic, strong) UIColor *baseFillColor;
@property (nonatomic, strong) SKShapeNode *body;
@property (nonatomic, strong) SKShapeNode *hpFill;

@end

@implementation EnemyNode
@end

#pragma mark - 敌方 projectile

@interface ProjectileNode : SKNode
@property (nonatomic) CGVector vel;
@property (nonatomic) double damage;
@property (nonatomic) double remainLife;
@end

@implementation ProjectileNode
@end

#pragma mark - 技能按钮

@interface USSkillButton : SKNode
@property (nonatomic) NSInteger skillIndex;
@property (nonatomic) double radius;
@property (nonatomic, strong) SKShapeNode *bg;
@property (nonatomic, strong) SKLabelNode *glyph;
@property (nonatomic, strong) SKLabelNode *keyLabel;
@property (nonatomic, strong) SKLabelNode *lockLabel;
@property (nonatomic, strong) SKShapeNode *cdMask;
@property (nonatomic, strong) SKLabelNode *cdLabel;
@end

@implementation USSkillButton
@end

#pragma mark - 场景状态

typedef NS_ENUM(NSInteger, USViewState) {
    USViewStateTitle = 0,
    USViewStateBattle,
    USViewStateEquip,
    USViewStateVictory,
    USViewStateDefeat
};

#pragma mark - 游戏主场景

@interface GameScene : SKScene {
    double _skillCdLeft[USSkillCount];
}

@property (nonatomic) USViewState viewState;
@property (nonatomic, strong) USGameState *model;

@property (nonatomic, strong) SKNode *bgNode;
@property (nonatomic, strong) SKNode *worldNode;
@property (nonatomic, strong) SKNode *hudNode;
@property (nonatomic, strong) SKNode *overlayNode;

// 玩家 (夏侯惇)
@property (nonatomic, strong) SKNode *player;
@property (nonatomic, strong) SKShapeNode *playerBody;
@property (nonatomic, strong) SKNode *weaponNode;
@property (nonatomic) double playerHp;
@property (nonatomic) CGPoint moveTarget;
@property (nonatomic) BOOL hasMoveTarget;
@property (nonatomic) double playerAtkTimer;
@property (nonatomic) double playerFlashUntil;
@property (nonatomic) double aimX, aimY;

// 战斗实体
@property (nonatomic, strong) NSMutableArray<EnemyNode *> *enemies;
@property (nonatomic, strong) NSMutableArray<ProjectileNode *> *projectiles;

// 关卡/波次
@property (nonatomic) NSInteger curStage;
@property (nonatomic) BOOL extremeMode;
@property (nonatomic, strong) NSArray<NSArray<NSNumber *> *> *wavePlan;
@property (nonatomic) NSInteger waveIndex;
@property (nonatomic) double nextWaveIn;
@property (nonatomic) BOOL clearScheduled;
@property (nonatomic) double clearTimer;
@property (nonatomic, copy) NSString *bossName;
@property (nonatomic, weak) EnemyNode *bossEnemy;
@property (nonatomic) BOOL pendingExtremeToast;

// HUD
@property (nonatomic, strong) SKShapeNode *hpFill;
@property (nonatomic, strong) SKLabelNode *hpLabel;
@property (nonatomic, strong) SKShapeNode *expFill;
@property (nonatomic, strong) SKLabelNode *lvLabel;
@property (nonatomic, strong) SKLabelNode *goldLabel;
@property (nonatomic, strong) SKLabelNode *matLabel;
@property (nonatomic, strong) SKLabelNode *stageLabel;
@property (nonatomic, strong) SKNode *bossBarNode;
@property (nonatomic, strong) SKShapeNode *bossHpFill;
@property (nonatomic, strong) SKLabelNode *bossNameLabel;

@property (nonatomic, strong) NSMutableArray<USSkillButton *> *skillButtons;
@property (nonatomic, strong) SKLabelNode *toastLabel;

// 菜单按钮 (标题/胜利/战败/装备界面共用命中表)
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *menuButtons;
@property (nonatomic) USViewState equipReturnState;
@property (nonatomic) double confirmNewGameAt;

@property (nonatomic) NSTimeInterval lastUpdate;
@property (nonatomic) NSTimeInterval nowTime;
@property (nonatomic) NSTimeInterval shakeUntil;

// 数字键 → 技能 (由 GameViewController 转发硬件键盘事件)
- (void)handleKeyPresses:(NSSet<UIPress *> *)presses;

@end

@implementation GameScene

#pragma mark 初始化

- (instancetype)initWithSize:(CGSize)size {
    self = [super initWithSize:size];
    if (self) {
        self.scaleMode = SKSceneScaleModeResizeFill;
        self.backgroundColor = USC(8, 9, 16, 1);

        self.model = [USGameState shared];
        [self.model loadFromDefaults];

        self.enemies = [NSMutableArray array];
        self.projectiles = [NSMutableArray array];
        self.skillButtons = [NSMutableArray array];
        self.menuButtons = [NSMutableArray array];
        for (NSInteger i = 0; i < USSkillCount; i++) _skillCdLeft[i] = 0;

        self.worldNode = [SKNode node];
        self.worldNode.zPosition = 0;
        [self addChild:self.worldNode];

        [self buildBackground];
        [self buildPlayer];

        self.hudNode = [SKNode node];
        self.hudNode.zPosition = 100;
        self.hudNode.hidden = YES;
        [self addChild:self.hudNode];
        [self buildHUDContent];

        self.overlayNode = [SKNode node];
        self.overlayNode.zPosition = 200;
        [self addChild:self.overlayNode];

        [self buildToast];

        self.playerHp = [self.model maxHp];
        self.lastUpdate = 0;
        self.nowTime = 0;

        [self showTitle];
    }
    return self;
}

#pragma mark 背景 — 三国幽冥剪影风 (纯代码绘制)

- (void)buildBackground {
    self.bgNode = [SKNode node];
    self.bgNode.zPosition = -100;
    [self addChild:self.bgNode];

    double W = self.size.width, H = self.size.height;
    double skyH = H * 0.42;
    double hy = H - skyH;   // 地平线

    // 大地底色
    SKShapeNode *ground = USRectNode(CGSizeMake(W, H), USC(10, 12, 20, 1));
    ground.position = CGPointMake(W / 2, H / 2);
    [self.bgNode addChild:ground];

    // 幽冥天空渐变横带 (上暗下微明)
    NSInteger bands = 10;
    double bh = skyH / bands + 1;
    for (NSInteger i = 0; i < bands; i++) {
        double f = (double)i / (double)(bands - 1);   // 0=最下(靠近地平线, 稍亮)
        UIColor *c = USC(6 + 14 * f, 7 + 19 * f, 14 + 38 * f, 1);
        SKShapeNode *b = USRectNode(CGSizeMake(W, bh), c);
        b.position = CGPointMake(W / 2, hy - bh * (i + 0.5));
        [self.bgNode addChild:b];
    }

    // 魔月
    SKShapeNode *glow = USCircleNode(64, USC(200, 210, 235, 0.08), nil, 0);
    glow.position = CGPointMake(W * 0.78, H * 0.80);
    [self.bgNode addChild:glow];
    SKShapeNode *moon = USCircleNode(38, USC(205, 212, 232, 0.9), nil, 0);
    moon.position = CGPointMake(W * 0.78, H * 0.80);
    [self.bgNode addChild:moon];

    // 远山剪影 (两层)
    [self addMountainRangeBaseY:hy peakMin:34 peakMax:86 color:USC(9, 11, 20, 1) alpha:0.95 seed:3];
    [self addMountainRangeBaseY:hy peakMin:16 peakMax:44 color:USC(5, 6, 12, 1) alpha:1.0 seed:7];

    // 地面暗纹
    for (NSInteger i = 1; i <= 6; i++) {
        double y = hy * i / 7.0;
        SKShapeNode *ln = USRectNode(CGSizeMake(W, 1), USC(120, 140, 190, 0.05));
        ln.position = CGPointMake(W / 2, y);
        [self.bgNode addChild:ln];
    }

    // 枯树剪影
    [self addDeadTreeAt:CGPointMake(W * 0.14, H * 0.20) scale:1.0];
    [self addDeadTreeAt:CGPointMake(W * 0.86, H * 0.24) scale:0.8];

    // "魏" 字军旗
    [self addBannerAt:CGPointMake(W * 0.10, H * 0.52) ch:@"魏"];
    [self addBannerAt:CGPointMake(W * 0.90, H * 0.56) ch:@"魏"];

    // 底部冥雾
    SKShapeNode *fog = USRectNode(CGSizeMake(W, H * 0.14), USC(0, 0, 0, 0.28));
    fog.position = CGPointMake(W / 2, H * 0.07);
    [self.bgNode addChild:fog];

    // 幽魂粒子
    for (NSInteger i = 0; i < 8; i++) [self addSoulWisp];
}

- (void)addMountainRangeBaseY:(double)baseY peakMin:(double)pmin peakMax:(double)pmax
                        color:(UIColor *)color alpha:(double)alpha seed:(NSInteger)seed {
    double W = self.size.width;
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, -10, baseY - 20);
    NSInteger peaks = 7;
    for (NSInteger i = 0; i <= peaks; i++) {
        double x = W * i / (double)peaks;
        double h = pmin + ((seed * 37 + i * 53) % 100) / 100.0 * (pmax - pmin);
        CGPathAddLineToPoint(p, NULL, x - W / (double)peaks * 0.5, baseY + h * 0.55);
        CGPathAddLineToPoint(p, NULL, x, baseY + h);
    }
    CGPathAddLineToPoint(p, NULL, W + 10, baseY - 20);
    CGPathCloseSubpath(p);
    SKShapeNode *m = USBezierNode(p, color, nil, 0, alpha);
    [self.bgNode addChild:m];
}

- (void)addDeadTreeAt:(CGPoint)pos scale:(double)s {
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, pos.x, pos.y);
    CGPathAddLineToPoint(p, NULL, pos.x + 4 * s, pos.y + 46 * s);
    CGPathAddLineToPoint(p, NULL, pos.x - 2 * s, pos.y + 84 * s);
    CGPathMoveToPoint(p, NULL, pos.x + 3 * s, pos.y + 40 * s);
    CGPathAddLineToPoint(p, NULL, pos.x + 26 * s, pos.y + 62 * s);
    CGPathMoveToPoint(p, NULL, pos.x + 1 * s, pos.y + 58 * s);
    CGPathAddLineToPoint(p, NULL, pos.x - 22 * s, pos.y + 74 * s);
    SKShapeNode *t = USBezierNode(p, nil, USC(18, 20, 30, 1), 3.5, 0.9);
    [self.bgNode addChild:t];
}

- (void)addBannerAt:(CGPoint)pos ch:(NSString *)ch {
    SKNode *b = [SKNode node];
    b.position = pos;
    b.zPosition = -60;
    SKShapeNode *pole = USRectNode(CGSizeMake(4, 150), USC(30, 26, 24, 1));
    pole.position = CGPointMake(0, -40);
    [b addChild:pole];
    SKShapeNode *flag = USRectNode(CGSizeMake(34, 92), USC(96, 22, 28, 0.95));
    flag.strokeColor = USC(200, 160, 80, 0.5);
    flag.lineWidth = 1.5;
    flag.position = CGPointMake(0, 6);
    [b addChild:flag];
    SKLabelNode *lb = USLabel(ch, 20, USC(230, 200, 130, 1));
    lb.position = CGPointMake(0, 6);
    [b addChild:lb];
    [self.bgNode addChild:b];
    SKAction *sway = [SKAction customActionWithDuration:3.4 actionBlock:^(SKNode *node, CGFloat t) {
        flag.zRotation = 0.05 * sinf((float)(t * 1.9));
        lb.zRotation = flag.zRotation;
    }];
    [b runAction:[SKAction repeatActionForever:sway]];
}

- (void)addSoulWisp {
    double W = self.size.width, H = self.size.height;
    SKShapeNode *w = USCircleNode(2.5 + arc4random_uniform(3) * 0.8, USC(140, 235, 180, 0.3), nil, 0);
    w.zPosition = -50;
    CGPoint from = CGPointMake(30 + arc4random_uniform((uint32_t)MAX(1, W - 60)),
                               60 + arc4random_uniform((uint32_t)MAX(1, H - 160)));
    w.position = from;
    [self.bgNode addChild:w];
    double dur = 6.0 + arc4random_uniform(50) / 10.0;
    double drift = (arc4random_uniform(2) ? 1 : -1) * (20.0 + arc4random_uniform(40));
    SKAction *anim = [SKAction customActionWithDuration:dur actionBlock:^(SKNode *node, CGFloat t) {
        CGFloat pr = t / dur;
        w.position = CGPointMake(from.x + drift * pr, from.y + 180 * pr);
        w.alpha = 0.30 * (pr < 0.25 ? pr / 0.25 : (pr > 0.75 ? (1.0 - pr) / 0.25 : 1.0));
    }];
    [w runAction:[SKAction repeatActionForever:anim]];
}

#pragma mark 玩家 — 夏侯惇

- (void)buildPlayer {
    self.player = [SKNode node];
    self.player.zPosition = 50;
    [self.worldNode addChild:self.player];

    SKShapeNode *shadow = USCircleNode(1, USC(0, 0, 0, 0.35), nil, 0);
    shadow.xScale = 22; shadow.yScale = 8;
    shadow.position = CGPointMake(0, -24);
    [self.player addChild:shadow];

    self.playerBody = USCircleNode(1, USC(30, 40, 64, 1), USC(96, 128, 190, 1), 2);
    self.playerBody.xScale = 17; self.playerBody.yScale = 21;
    [self.player addChild:self.playerBody];

    // 红色披风
    SKShapeNode *sash = USRectNode(CGSizeMake(7, 26), USC(150, 32, 38, 1));
    sash.position = CGPointMake(-11, -2);
    sash.zRotation = 0.35;
    [self.player addChild:sash];

    // 头部 + 独眼 (夏侯惇啖睛) + 蒙布
    SKShapeNode *head = USCircleNode(11, USC(24, 32, 52, 1), USC(96, 128, 190, 1), 2);
    head.position = CGPointMake(0, 26);
    [self.player addChild:head];
    SKShapeNode *band = USRectNode(CGSizeMake(20, 5), USC(12, 14, 22, 1));
    band.position = CGPointMake(0, 28);
    [self.player addChild:band];
    SKShapeNode *eye = USCircleNode(2.6, USC(255, 70, 60, 1), nil, 0);
    eye.position = CGPointMake(5, 28);
    [self.player addChild:eye];

    // 大刀
    self.weaponNode = [SKNode node];
    self.weaponNode.position = CGPointMake(15, 4);
    self.weaponNode.zRotation = -0.6;
    [self.player addChild:self.weaponNode];
    SKShapeNode *blade = USRectNode(CGSizeMake(38, 5), USC(196, 206, 222, 1));
    blade.position = CGPointMake(21, 2);
    blade.zRotation = 0.12;
    [self.weaponNode addChild:blade];
    SKShapeNode *tip = USCircleNode(3, USC(230, 238, 250, 1), nil, 0);
    tip.position = CGPointMake(40, 5);
    [self.weaponNode addChild:tip];
    SKShapeNode *guard = USCircleNode(4, USC(210, 170, 80, 1), nil, 0);
    guard.position = CGPointMake(3, 0);
    [self.weaponNode addChild:guard];

    SKLabelNode *nm = USLabel(@"夏侯惇", 11, USC(200, 210, 235, 0.85));
    nm.position = CGPointMake(0, -38);
    [self.player addChild:nm];
}

#pragma mark HUD

- (SKShapeNode *)leftOriginBarWithWidth:(double)w height:(double)h color:(UIColor *)c {
    SKShapeNode *n = [SKShapeNode node];
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, 0, -h / 2);
    CGPathAddLineToPoint(p, NULL, w, -h / 2);
    CGPathAddLineToPoint(p, NULL, w, h / 2);
    CGPathAddLineToPoint(p, NULL, 0, h / 2);
    CGPathCloseSubpath(p);
    n.path = p;
    n.fillColor = c;
    return n;
}

- (void)buildHUDContent {
    double W = self.size.width, H = self.size.height;

    // 顶栏底
    SKShapeNode *bar = USRectNode(CGSizeMake(W, 66), USC(6, 8, 14, 0.72));
    bar.position = CGPointMake(W / 2, H - 33);
    [self.hudNode addChild:bar];

    // 名字 + 等级
    self.lvLabel = USLabel(@"", 12, USC(235, 240, 255, 1));
    self.lvLabel.horizontalAlignmentMode = SKLabelHorizontalAlignmentModeLeft;
    self.lvLabel.position = CGPointMake(14, H - 15);
    [self.hudNode addChild:self.lvLabel];

    // HP 条
    SKShapeNode *hpBg = USRectNode(CGSizeMake(200, 13), USC(24, 10, 14, 0.9));
    hpBg.position = CGPointMake(114, H - 33);
    [self.hudNode addChild:hpBg];
    self.hpFill = [self leftOriginBarWithWidth:200 height:13 color:USC(200, 46, 52, 1)];
    self.hpFill.position = CGPointMake(14, H - 33);
    [self.hudNode addChild:self.hpFill];
    self.hpLabel = USLabel(@"", 10, USC(255, 255, 255, 0.95));
    self.hpLabel.position = CGPointMake(114, H - 33);
    [self.hudNode addChild:self.hpLabel];

    // EXP 条
    SKShapeNode *expBg = USRectNode(CGSizeMake(200, 5), USC(16, 14, 30, 0.9));
    expBg.position = CGPointMake(114, H - 50);
    [self.hudNode addChild:expBg];
    self.expFill = [self leftOriginBarWithWidth:200 height:5 color:USC(150, 90, 220, 1)];
    self.expFill.position = CGPointMake(14, H - 50);
    [self.hudNode addChild:self.expFill];

    // 金币
    SKShapeNode *coin = USCircleNode(7, USC(230, 190, 80, 1), USC(150, 110, 40, 1), 1.5);
    coin.position = CGPointMake(231, H - 15);
    [self.hudNode addChild:coin];
    self.goldLabel = USLabel(@"0", 12, USC(240, 210, 130, 1));
    self.goldLabel.horizontalAlignmentMode = SKLabelHorizontalAlignmentModeLeft;
    self.goldLabel.position = CGPointMake(243, H - 15);
    [self.hudNode addChild:self.goldLabel];

    // 材料
    self.matLabel = USLabel(@"", 10, USC(170, 200, 180, 0.95));
    self.matLabel.horizontalAlignmentMode = SKLabelHorizontalAlignmentModeLeft;
    self.matLabel.position = CGPointMake(231, H - 45);
    [self.hudNode addChild:self.matLabel];

    // 关卡标签
    self.stageLabel = USLabel(@"", 15, USC(220, 200, 150, 1));
    self.stageLabel.position = CGPointMake(W / 2, H - 86);
    [self.hudNode addChild:self.stageLabel];

    // BOSS 血条
    self.bossBarNode = [SKNode node];
    self.bossBarNode.hidden = YES;
    double bw = MIN(360, W - 60);
    self.bossNameLabel = USLabel(@"", 12, USC(255, 120, 120, 1));
    self.bossNameLabel.position = CGPointMake(0, 15);
    [self.bossBarNode addChild:self.bossNameLabel];
    SKShapeNode *bossBg = USRectNode(CGSizeMake(bw, 9), USC(20, 10, 14, 0.9));
    [self.bossBarNode addChild:bossBg];
    self.bossHpFill = [self leftOriginBarWithWidth:bw height:9 color:USC(220, 60, 60, 1)];
    self.bossHpFill.position = CGPointMake(-bw / 2, 0);
    [self.bossBarNode addChild:self.bossHpFill];
    self.bossBarNode.position = CGPointMake(W / 2, H - 112);
    [self.hudNode addChild:self.bossBarNode];

    // 技能栏
    [self buildSkillBar];

    // 操作提示
    SKLabelNode *hint = USLabel(@"拖动移动 · 自动普攻", 9, USC(150, 160, 190, 0.55));
    hint.position = CGPointMake(W / 2, 14);
    [self.hudNode addChild:hint];
}

- (void)buildSkillBar {
    double W = self.size.width;
    NSInteger n = USSkillCount;
    double gap = 8.0;
    double r = MIN(30.0, (W - 20.0 - gap * (n - 1)) / (2.0 * n));
    double total = n * 2 * r + (n - 1) * gap;
    double x0 = (W - total) / 2.0 + r;
    double y = 20.0 + r + 26.0;

    for (NSInteger i = 0; i < n; i++) {
        USSkillButton *b = [[USSkillButton alloc] init];
        b.skillIndex = i;
        b.radius = r;
        b.position = CGPointMake(x0 + i * (2 * r + gap), y);

        b.bg = USCircleNode(r, USC(16, 20, 34, 0.92), USSkillColor(i), 2);
        [b addChild:b.bg];

        b.glyph = USLabel(kSkillDefs[i].name, r * 0.52, USC(235, 238, 250, 1));
        [b addChild:b.glyph];

        b.keyLabel = USLabel([NSString stringWithFormat:@"%ld", (long)(i + 1)], r * 0.36, USC(170, 180, 210, 0.9));
        b.keyLabel.position = CGPointMake(r * 0.62, r * 0.62);
        [b addChild:b.keyLabel];

        b.cdMask = USCircleNode(r, USC(0, 0, 0, 1), nil, 0);
        b.cdMask.alpha = 0;
        [b addChild:b.cdMask];

        b.cdLabel = USLabel(@"", r * 0.55, USC(255, 255, 255, 1));
        [b addChild:b.cdLabel];

        b.lockLabel = USLabel(@"", r * 0.42, USC(220, 130, 130, 1));
        b.lockLabel.position = CGPointMake(0, -r * 0.02);
        b.lockLabel.hidden = YES;
        [b addChild:b.lockLabel];

        [self.skillButtons addObject:b];
        [self.hudNode addChild:b];
    }
}

- (void)buildToast {
    self.toastLabel = USLabel(@"", 16, USC(255, 230, 160, 1));
    self.toastLabel.position = CGPointMake(self.size.width / 2, self.size.height - 150);
    self.toastLabel.zPosition = 300;
    self.toastLabel.alpha = 0;
    [self addChild:self.toastLabel];
}

- (void)toast:(NSString *)msg {
    self.toastLabel.text = msg;
    self.toastLabel.alpha = 1;
    [self.toastLabel removeActionForKey:@"usToast"];
    SKAction *seq = [SKAction sequence:@[
        [SKAction waitForDuration:1.5],
        [SKAction fadeAlphaTo:0 duration:0.45],
        [SKAction runBlock:^{ self.toastLabel.alpha = 0; }]
    ]];
    [self.toastLabel runAction:seq withKey:@"usToast"];
}

#pragma mark 菜单按钮与覆盖层

- (void)clearOverlay {
    [self.overlayNode removeAllChildren];
    [self.menuButtons removeAllObjects];
}

- (SKNode *)menuButtonWithTitle:(NSString *)title centerX:(double)cx centerY:(double)cy
                          width:(double)w height:(double)h fontSize:(CGFloat)fs
                        handler:(void (^)(void))handler {
    SKNode *btn = [SKNode node];
    btn.position = CGPointMake(cx, cy);
    SKShapeNode *bg = USRectNode(CGSizeMake(w, h), USC(24, 30, 48, 0.95));
    bg.strokeColor = USC(120, 140, 200, 0.8);
    bg.lineWidth = 1.5;
    [btn addChild:bg];
    SKLabelNode *lb = USLabel(title, fs, USC(230, 235, 250, 1));
    [btn addChild:lb];
    [self.overlayNode addChild:btn];
    CGRect r = CGRectMake(cx - w / 2, cy - h / 2, w, h);
    [self.menuButtons addObject:@{@"rect": [NSValue valueWithCGRect:r], @"action": [handler copy]}];
    return btn;
}

- (BOOL)handleMenuTouch:(CGPoint)p {
    for (NSDictionary *mb in self.menuButtons) {
        CGRect r = [mb[@"rect"] CGRectValue];
        if (CGRectContainsPoint(r, p)) {
            void (^act)(void) = mb[@"action"];
            if (act) act();
            return YES;
        }
    }
    return NO;
}

- (SKShapeNode *)dimLayer {
    SKShapeNode *dim = USRectNode(self.size, USC(4, 5, 10, 0.82));
    dim.position = CGPointMake(self.size.width / 2, self.size.height / 2);
    return dim;
}

#pragma mark 标题界面 (新的旅程 / 继续 / 极限模式 / 整备)

- (void)showTitle {
    self.viewState = USViewStateTitle;
    [self clearBattlefield];
    [self clearOverlay];
    self.hudNode.hidden = YES;
    self.bossBarNode.hidden = YES;

    double W = self.size.width, H = self.size.height;
    [self.overlayNode addChild:[self dimLayer]];

    SKLabelNode *t1 = USLabel(@"亡 灵 杀 手", 42, USC(212, 62, 62, 1));
    t1.position = CGPointMake(W / 2, H * 0.80);
    [self.overlayNode addChild:t1];
    SKLabelNode *t2 = USLabel(@"夏 侯 惇", 28, USC(235, 225, 200, 1));
    t2.position = CGPointMake(W / 2, H * 0.735);
    [self.overlayNode addChild:t2];
    SKLabelNode *t3 = USLabel(@"Undead Slayer · 三国幽冥录", 13, USC(150, 160, 190, 0.9));
    t3.position = CGPointMake(W / 2, H * 0.695);
    [self.overlayNode addChild:t3];

    NSString *info;
    if (self.model.hasSave) {
        info = [NSString stringWithFormat:@"夏侯惇 Lv.%ld ｜ 金币 %ld ｜ 主线第 %ld 关",
                (long)self.model.level, (long)self.model.gold,
                (long)MIN(self.model.stage, kTotalStages)];
    } else {
        info = @"尚无存档 — 开启你的旅程";
    }
    SKLabelNode *infoLabel = USLabel(info, 12, USC(180, 190, 215, 0.95));
    infoLabel.position = CGPointMake(W / 2, H * 0.63);
    [self.overlayNode addChild:infoLabel];

    double by = H * 0.47;
    double gap = 62;
    NSInteger slot = 0;
    if (self.model.hasSave) {
        [self menuButtonWithTitle:@"继 续 冒 险" centerX:W / 2 centerY:by - gap * slot
                           width:220 height:46 fontSize:17
                          handler:^{ [self continueGame]; }];
        slot++;
    }
    [self menuButtonWithTitle:@"新 的 旅 程" centerX:W / 2 centerY:by - gap * slot
                       width:220 height:46 fontSize:17
                      handler:^{
        NSTimeInterval now = self.nowTime;
        if (now < self.confirmNewGameAt) {
            self.confirmNewGameAt = 0;
            [self startNewGame];
        } else {
            self.confirmNewGameAt = now + 3.0;
            [self toast:@"再次点击【新的旅程】确认：将覆盖现有进度"];
        }
    }];
    slot++;
    if (self.model.extremeUnlocked) {
        [self menuButtonWithTitle:@"极 限 模 式" centerX:W / 2 centerY:by - gap * slot
                           width:220 height:46 fontSize:17
                          handler:^{ [self startExtreme]; }];
        slot++;
    }
    [self menuButtonWithTitle:@"整 备 装 备" centerX:W / 2 centerY:by - gap * slot
                       width:220 height:46 fontSize:17
                      handler:^{ [self openEquipment]; }];

    SKLabelNode *h1 = USLabel(@"拖动屏幕移动 · 靠近敌人自动普攻", 12, USC(140, 150, 175, 0.8));
    h1.position = CGPointMake(W / 2, H * 0.13);
    [self.overlayNode addChild:h1];
    SKLabelNode *h2 = USLabel(@"数字键 1-7 或点按底部按钮释放技能", 12, USC(140, 150, 175, 0.8));
    h2.position = CGPointMake(W / 2, H * 0.105);
    [self.overlayNode addChild:h2];
    SKLabelNode *ver = USLabel(@"Objective-C + SpriteKit 纯代码复刻", 9, USC(110, 118, 140, 0.7));
    ver.position = CGPointMake(W / 2, H * 0.04);
    [self.overlayNode addChild:ver];
}

- (void)startNewGame {
    [self.model resetAll];
    [self.model saveToDefaults];   // 立即建档
    [self startStage:1 extreme:NO];
}

- (void)continueGame {
    NSInteger s = MIN(MAX(self.model.stage, 1), kTotalStages);
    [self startStage:s extreme:NO];
}

- (void)startExtreme {
    NSInteger s = MIN(MAX(self.model.extremeStage, 1), kTotalStages);
    [self startStage:s extreme:YES];
}

#pragma mark 关卡流程

- (void)startStage:(NSInteger)stageNum extreme:(BOOL)extreme {
    self.curStage = MIN(MAX(stageNum, 1), kTotalStages);
    self.extremeMode = extreme;
    self.viewState = USViewStateBattle;
    [self clearOverlay];
    [self clearBattlefield];

    self.hudNode.hidden = NO;
    self.player.position = CGPointMake(self.size.width * 0.5, self.size.height * 0.40);
    self.playerHp = [self.model maxHp];
    self.hasMoveTarget = NO;
    self.playerAtkTimer = 0;
    self.aimX = 1; self.aimY = 0;
    self.playerFlashUntil = 0;
    for (NSInteger i = 0; i < USSkillCount; i++) _skillCdLeft[i] = 0;

    // BOSS 名
    if (self.curStage % kBossStageStep == 0) {
        NSArray<NSString *> *names = USBossNameList();
        NSInteger idx = self.curStage / kBossStageStep - 1;
        self.bossName = names[(NSUInteger)MIN(idx, (NSInteger)names.count - 1)];
    } else {
        self.bossName = nil;
    }

    [self buildWavePlanForStage:self.curStage extreme:extreme];
    self.waveIndex = -1;
    self.nextWaveIn = 1.0;
    self.clearScheduled = NO;
    self.bossEnemy = nil;
    self.bossBarNode.hidden = YES;

    // 战斗内"菜单"按钮 (放弃本关回标题)
    double W = self.size.width, H = self.size.height;
    [self menuButtonWithTitle:@"菜单" centerX:W - 34 centerY:H - 33 width:56 height:28 fontSize:11
                      handler:^{ [self showTitle]; }];

    if (self.bossName) {
        [self toast:[NSString stringWithFormat:@"BOSS 关 — %@ 来袭！", self.bossName]];
    } else {
        [self toast:[NSString stringWithFormat:@"第 %ld 关 — 敌军来袭", (long)self.curStage]];
    }
}

- (void)buildWavePlanForStage:(NSInteger)stageNum extreme:(BOOL)extreme {
    NSMutableArray<NSArray<NSNumber *> *> *plan = [NSMutableArray array];
    BOOL isBoss = (stageNum % kBossStageStep == 0);
    if (isBoss) {
        NSMutableArray *w0 = [NSMutableArray array];
        [w0 addObject:@(USEnemyBoss)];
        [w0 addObject:@(USEnemyWraith)];
        [w0 addObject:@(USEnemyWraith)];
        if (stageNum >= 10) [w0 addObject:@(USEnemyArcher)];
        [plan addObject:w0];
        if (stageNum >= 20) {
            NSMutableArray *w1 = [NSMutableArray array];
            [w1 addObject:@(USEnemyElite)];
            [w1 addObject:@(USEnemySoldier)];
            [w1 addObject:@(USEnemySoldier)];
            [plan addObject:w1];
        }
    } else {
        NSInteger waveCount = stageNum >= 7 ? 3 : 2;
        if (extreme) waveCount += 1;
        NSInteger perWave = 3 + stageNum / 3 + (extreme ? 1 : 0);
        if (perWave > 9) perWave = 9;
        for (NSInteger w = 0; w < waveCount; w++) {
            NSMutableArray *wave = [NSMutableArray array];
            for (NSInteger i = 0; i < perWave; i++) {
                USEnemyType t = USEnemySoldier;
                NSInteger roll = (NSInteger)arc4random_uniform(100);
                if (stageNum < 3) {
                    t = (roll < 50) ? USEnemySoldier : USEnemyWraith;
                } else if (stageNum < 6) {
                    if (roll < 40) t = USEnemySoldier;
                    else if (roll < 75) t = USEnemyWraith;
                    else t = USEnemyArcher;
                } else {
                    if (roll < 32) t = USEnemySoldier;
                    else if (roll < 60) t = USEnemyWraith;
                    else if (roll < 85) t = USEnemyArcher;
                    else t = USEnemyElite;
                }
                [wave addObject:@(t)];
            }
            [plan addObject:wave];
        }
    }
    self.wavePlan = plan;
}

- (void)spawnNextWave {
    self.waveIndex += 1;
    if (self.waveIndex >= (NSInteger)self.wavePlan.count) return;
    NSArray<NSNumber *> *wave = self.wavePlan[(NSUInteger)self.waveIndex];
    for (NSNumber *tn in wave) {
        [self spawnEnemy:(USEnemyType)tn.integerValue];
    }
    self.nextWaveIn = 1.4;
    if (self.wavePlan.count > 1) {
        [self toast:[NSString stringWithFormat:@"第 %ld / %ld 波", (long)(self.waveIndex + 1), (long)self.wavePlan.count]];
    }
}

- (CGPoint)randomSpawnPoint {
    double W = self.size.width, H = self.size.height;
    CGPoint p = CGPointMake(W / 2, H * 0.8);
    for (NSInteger tries = 0; tries < 10; tries++) {
        double x, y;
        switch (arc4random_uniform(4)) {
            case 0: x = 40 + arc4random_uniform((uint32_t)MAX(1, W - 80)); y = H - 95; break;
            case 1: x = 40 + arc4random_uniform((uint32_t)MAX(1, W - 80)); y = 145; break;
            case 2: x = 42; y = 145 + arc4random_uniform((uint32_t)MAX(1, H - 245)); break;
            default: x = W - 42; y = 145 + arc4random_uniform((uint32_t)MAX(1, H - 245)); break;
        }
        p = CGPointMake(x, y);
        if (hypot(x - self.player.position.x, y - self.player.position.y) > 180) break;
    }
    return p;
}

- (void)spawnEnemy:(USEnemyType)type {
    const USEnemyDef *d = &kEnemyDefs[type];
    EnemyNode *e = [[EnemyNode alloc] init];
    e.type = type;
    double hpScale = 1.0 + 0.32 * (self.curStage - 1);
    double atkScale = 1.0 + 0.22 * (self.curStage - 1);
    if (self.extremeMode) { hpScale *= 2.2; atkScale *= 1.7; }   // 极限模式: 敌人更强
    e.maxHp = e.hp = d->hp * hpScale;
    e.atkStat = d->atk * atkScale;
    e.defStat = d->def + self.curStage / 3.0;
    e.speedStat = d->speed * (self.extremeMode ? 1.15 : 1.0);
    e.rangeStat = d->range;
    e.atkCdStat = d->atkCd;
    e.radius = d->radius;
    e.atkTimer = 0.6 + arc4random_uniform(60) / 100.0;
    e.burnTickAt = 0;
    e.slowFactor = 0.35;
    e.titleName = d->name;

    if (type == USEnemyBoss) {
        e.titleName = self.bossName ?: d->name;
        e.bossActionCd = 2.0;
        self.bossEnemy = e;
        self.bossBarNode.hidden = NO;
        self.bossNameLabel.text = [NSString stringWithFormat:@"BOSS · %@", e.titleName];
    }

    if (type == USEnemyBoss) {
        e.position = CGPointMake(self.size.width * 0.5, self.size.height * 0.72);
    } else {
        e.position = [self randomSpawnPoint];
    }

    [self buildEnemyVisual:e];
    [self.worldNode addChild:e];
    [self.enemies addObject:e];
    [self spawnEffectAt:e.position];
}

- (void)buildEnemyVisual:(EnemyNode *)e {
    UIColor *base;
    switch (e.type) {
        case USEnemyWraith:  base = USC(96, 168, 128, 0.85); break;
        case USEnemySoldier: base = USC(96, 108, 138, 1); break;
        case USEnemyArcher:  base = USC(132, 98, 172, 1); break;
        case USEnemyElite:   base = USC(128, 92, 62, 1); break;
        default:             base = USC(126, 32, 40, 1); break;
    }
    e.baseFillColor = base;

    SKShapeNode *body;
    switch (e.type) {
        case USEnemyWraith: {
            body = USCircleNode(1, base, USC(160, 235, 195, 0.9), 1.5);
            body.xScale = 13; body.yScale = 17;
            SKShapeNode *e1 = USCircleNode(2, USC(10, 20, 16, 1), nil, 0);
            e1.position = CGPointMake(-4, 4);
            SKShapeNode *e2 = USCircleNode(2, USC(10, 20, 16, 1), nil, 0);
            e2.position = CGPointMake(4, 4);
            [e addChild:e1];
            [e addChild:e2];
            break;
        }
        case USEnemySoldier: {
            body = USCircleNode(15, base, USC(150, 165, 200, 0.9), 1.5);
            SKShapeNode *spear = USRectNode(CGSizeMake(3.5, 44), USC(170, 178, 195, 0.9));
            spear.position = CGPointMake(13, 4);
            spear.zRotation = 0.35;
            [e addChild:spear];
            break;
        }
        case USEnemyArcher: {
            body = USCircleNode(13, base, USC(185, 150, 225, 0.9), 1.5);
            SKShapeNode *bow = USRectNode(CGSizeMake(3, 30), USC(120, 90, 60, 1));
            bow.position = CGPointMake(-13, 2);
            bow.zRotation = -0.2;
            [e addChild:bow];
            break;
        }
        case USEnemyElite: {
            body = USCircleNode(20, base, USC(220, 180, 90, 1), 2.5);
            SKLabelNode *nm = USLabel(@"精英", 10, USC(240, 200, 120, 1));
            nm.position = CGPointMake(0, e.radius + 26);
            [e addChild:nm];
            break;
        }
        default: {   // BOSS
            body = USCircleNode(1, base, USC(235, 85, 85, 1), 3);
            body.xScale = 30; body.yScale = 34;
            // 双角
            CGMutablePathRef hp1 = CGPathCreateMutable();
            CGPathMoveToPoint(hp1, NULL, -22, 26);
            CGPathAddLineToPoint(hp1, NULL, -16, 46);
            CGPathAddLineToPoint(hp1, NULL, -8, 28);
            CGPathCloseSubpath(hp1);
            [e addChild:USBezierNode(hp1, USC(40, 10, 14, 1), nil, 0, 1)];
            CGMutablePathRef hp2 = CGPathCreateMutable();
            CGPathMoveToPoint(hp2, NULL, 22, 26);
            CGPathAddLineToPoint(hp2, NULL, 16, 46);
            CGPathAddLineToPoint(hp2, NULL, 8, 28);
            CGPathCloseSubpath(hp2);
            [e addChild:USBezierNode(hp2, USC(40, 10, 14, 1), nil, 0, 1)];
            SKLabelNode *nm = USLabel(e.titleName, 13, USC(255, 130, 130, 1));
            nm.position = CGPointMake(0, 58);
            [e addChild:nm];
            break;
        }
    }
    e.body = body;
    [e addChild:body];

    // 小血条 (BOSS 用顶部大血条)
    if (e.type != USEnemyBoss) {
        double bw = e.radius * 2.6;
        SKShapeNode *hpBg = USRectNode(CGSizeMake(bw, 4), USC(10, 12, 18, 0.8));
        hpBg.position = CGPointMake(0, e.radius + 12);
        [e addChild:hpBg];
        e.hpFill = [self leftOriginBarWithWidth:bw height:4 color:USC(210, 70, 70, 1)];
        e.hpFill.position = CGPointMake(-bw / 2, e.radius + 12);
        [e addChild:e.hpFill];
    }
}

- (void)clearBattlefield {
    for (EnemyNode *e in [self.enemies copy]) [e removeFromParent];
    [self.enemies removeAllObjects];
    self.bossEnemy = nil;
    [self clearProjectiles];
    self.hasMoveTarget = NO;
}

- (void)clearProjectiles {
    for (ProjectileNode *p in [self.projectiles copy]) [p removeFromParent];
    [self.projectiles removeAllObjects];
}

- (void)clampToArena:(SKNode *)n {
    double W = self.size.width, H = self.size.height;
    n.position = CGPointMake(
        MIN(MAX(n.position.x, kArenaSideMargin), W - kArenaSideMargin),
        MIN(MAX(n.position.y, kArenaBottomMargin), H - kArenaTopMargin));
}

#pragma mark 主循环

- (void)update:(CFTimeInterval)currentTime {
    self.nowTime = currentTime;
    if (self.lastUpdate <= 0) {
        self.lastUpdate = currentTime;
        return;
    }
    NSTimeInterval dt = currentTime - self.lastUpdate;
    self.lastUpdate = currentTime;
    if (dt <= 0) return;
    if (dt > 0.05) dt = 0.05;

    if (self.viewState == USViewStateBattle) {
        for (NSInteger i = 0; i < USSkillCount; i++) {
            if (_skillCdLeft[i] > 0) _skillCdLeft[i] = MAX(0, _skillCdLeft[i] - dt);
        }
        [self updatePlayer:dt];
        [self updateEnemies:dt];
        [self updateProjectiles:dt];
        [self updateWaveFlow:dt];
        [self updateHUD];
    }

    // 屏幕震动
    if (currentTime < self.shakeUntil) {
        self.worldNode.position = CGPointMake((arc4random_uniform(9) - 4), (arc4random_uniform(9) - 4));
    } else if (self.worldNode.position.x != 0 || self.worldNode.position.y != 0) {
        self.worldNode.position = CGPointZero;
    }
}

- (void)updatePlayer:(double)dt {
    // 朝目标点移动 (touchesBegan/Moved 设定目标)
    if (self.hasMoveTarget) {
        CGPoint p = self.player.position;
        double dx = self.moveTarget.x - p.x;
        double dy = self.moveTarget.y - p.y;
        double dist = hypot(dx, dy);
        if (dist < 8) {
            self.hasMoveTarget = NO;
        } else {
            double step = MIN(kPlayerSpeed * dt, dist);
            self.player.position = CGPointMake(p.x + dx / dist * step, p.y + dy / dist * step);
            self.aimX = dx / dist;
            self.aimY = dy / dist;
        }
    }
    [self clampToArena:self.player];

    // 靠近敌人自动普攻 (冷却驱动)
    self.playerAtkTimer -= dt;
    if (self.playerAtkTimer <= 0) {
        EnemyNode *t = [self nearestEnemyWithin:kPlayerAttackRange];
        if (t) {
            self.playerAtkTimer = kPlayerAttackCd;
            [self playerAttack:t];
        }
    }

    // 受击闪红
    if (self.nowTime < self.playerFlashUntil) {
        self.playerBody.fillColor = USC(180, 60, 60, 1);
    } else {
        self.playerBody.fillColor = USC(30, 40, 64, 1);
    }
}

- (void)updateEnemies:(double)dt {
    double now = self.nowTime;
    CGPoint pp = self.player.position;
    for (NSInteger i = (NSInteger)self.enemies.count - 1; i >= 0; i--) {
        EnemyNode *e = self.enemies[(NSUInteger)i];

        // 灼烧 Burn: DoT 跳字
        if (now < e.burnUntil) {
            e.hp -= e.burnDps * dt;
            if (now >= e.burnTickAt) {
                e.burnTickAt = now + 0.5;
                [self floatText:[NSString stringWithFormat:@"%.0f", e.burnDps * 0.5]
                              at:CGPointMake(e.position.x, e.position.y + e.radius + 8)
                           color:USC(255, 150, 60, 1) size:10];
            }
            if (e.hp <= 0) {
                [self killEnemy:e];
                continue;
            }
        }

        // 击退冲量衰减
        if (fabs(e.knockX) > 1 || fabs(e.knockY) > 1) {
            e.position = CGPointMake(e.position.x + e.knockX * dt, e.position.y + e.knockY * dt);
            double decay = MAX(0.0, 1.0 - 6.0 * dt);
            e.knockX *= decay;
            e.knockY *= decay;
        }

        // 眩晕 Shock / 石化 Petrify → 无法行动
        if (now < e.stunUntil || now < e.petrifyUntil) {
            [self refreshEnemyVisual:e now:now];
            continue;
        }

        double spd = e.speedStat;
        if (now < e.slowUntil) spd *= e.slowFactor;   // 冰冻 Freeze 减速

        if (e.type == USEnemyBoss) {
            [self updateBoss:e dt:dt now:now spd:spd];
        } else {
            [self updateRegularEnemy:e dt:dt spd:spd pp:pp];
        }
        [self clampToArena:e];
        [self refreshEnemyVisual:e now:now];
        if (e.hpFill) {
            e.hpFill.xScale = MAX(0.0001, e.hp / e.maxHp);
        }
    }
}

- (void)updateRegularEnemy:(EnemyNode *)e dt:(double)dt spd:(double)spd pp:(CGPoint)pp {
    double dx = pp.x - e.position.x;
    double dy = pp.y - e.position.y;
    double dist = hypot(dx, dy);
    double nx = dist > 0.001 ? dx / dist : 0;
    double ny = dist > 0.001 ? dy / dist : 0;
    e.atkTimer -= dt;

    if (e.type == USEnemyArcher) {
        // 远程: 保持距离
        if (dist < 170) {
            e.position = CGPointMake(e.position.x - nx * spd * dt, e.position.y - ny * spd * dt);
        } else if (dist > 280) {
            e.position = CGPointMake(e.position.x + nx * spd * dt, e.position.y + ny * spd * dt);
        }
        if (e.atkTimer <= 0 && dist < 340) {
            e.atkTimer = e.atkCdStat;
            [self fireEnemyProjectileFrom:e.position dirX:nx dirY:ny damage:e.atkStat * 0.8 speed:240];
        }
    } else {
        // 近战: 逼近并攻击
        if (dist > e.rangeStat * 0.85) {
            e.position = CGPointMake(e.position.x + nx * spd * dt, e.position.y + ny * spd * dt);
        } else if (e.atkTimer <= 0) {
            e.atkTimer = e.atkCdStat;
            [self damagePlayer:e.atkStat];
        }
    }
}

- (void)updateBoss:(EnemyNode *)e dt:(double)dt now:(double)now spd:(double)spd {
    // 狂化 (血量低于 30%)
    if (!e.enraged && e.hp < e.maxHp * 0.3) {
        e.enraged = YES;
        [self toast:[NSString stringWithFormat:@"%@ 狂怒了！", e.titleName]];
    }

    double dx = self.player.position.x - e.position.x;
    double dy = self.player.position.y - e.position.y;
    double dist = hypot(dx, dy);
    double nx = dist > 0.001 ? dx / dist : 0;
    double ny = dist > 0.001 ? dy / dist : 0;

    // 专属技能: 冲撞
    if (e.charging) {
        e.position = CGPointMake(e.position.x + e.chargeDirX * 640 * dt,
                                 e.position.y + e.chargeDirY * 640 * dt);
        if (dist < e.radius + 22) {
            [self damagePlayer:e.atkStat * 1.6];
            e.charging = NO;
            e.bossActionCd = 3.2;
            [self shakeScreen:0.25];
        } else if (now > e.chargeUntil) {
            e.charging = NO;
            e.bossActionCd = 2.2;
        }
        return;
    }

    // 常规移动 + 近战
    if (dist > e.rangeStat * 0.85) {
        e.position = CGPointMake(e.position.x + nx * spd * dt, e.position.y + ny * spd * dt);
    } else if (e.atkTimer <= 0) {
        e.atkTimer = e.atkCdStat * (e.enraged ? 0.6 : 1.0);
        [self damagePlayer:e.atkStat];
    }

    // 专属技能循环: 冲撞 / 亡魂弹环射 / 召唤援军
    e.bossActionCd -= dt;
    if (e.bossActionCd <= 0) {
        e.bossActionCd = 4.0 + arc4random_uniform(20) / 10.0;
        NSInteger act = (NSInteger)arc4random_uniform(10);
        if (act < 4 || dist > 300) {
            e.charging = YES;
            e.chargeUntil = now + 0.9;
            e.chargeDirX = nx;
            e.chargeDirY = ny;
            [self ringEffectAt:e.position radius:e.radius + 16 color:USC(255, 80, 80, 0.9) duration:0.3];
        } else if (act < 7) {
            NSInteger N = 12;
            double baseAng = arc4random_uniform(628) / 100.0;
            for (NSInteger k = 0; k < N; k++) {
                double ang = baseAng + 2 * M_PI * k / N;
                [self fireEnemyProjectileFrom:e.position dirX:cos(ang) dirY:sin(ang)
                                       damage:e.atkStat * 0.7 speed:230];
            }
            [self ringEffectAt:e.position radius:e.radius + 30 color:USC(180, 255, 190, 0.9) duration:0.35];
        } else {
            if (self.enemies.count < 9) {
                for (NSInteger k = 0; k < 2; k++) {
                    [self spawnEnemyAtOffset:CGPointMake(e.position.x + (k == 0 ? -60 : 60),
                                                         e.position.y + 40)];
                }
                [self toast:[NSString stringWithFormat:@"%@ 召唤了亡灵援军！", e.titleName]];
            } else {
                e.bossActionCd = 1.0;
            }
        }
    }
}

- (void)spawnEnemyAtOffset:(CGPoint)pos {
    const USEnemyDef *d = &kEnemyDefs[USEnemyWraith];
    EnemyNode *e = [[EnemyNode alloc] init];
    e.type = USEnemyWraith;
    double hpScale = 1.0 + 0.32 * (self.curStage - 1);
    if (self.extremeMode) hpScale *= 2.2;
    e.maxHp = e.hp = d->hp * hpScale;
    e.atkStat = d->atk * (1.0 + 0.22 * (self.curStage - 1)) * (self.extremeMode ? 1.7 : 1.0);
    e.defStat = d->def + self.curStage / 3.0;
    e.speedStat = d->speed;
    e.rangeStat = d->range;
    e.atkCdStat = d->atkCd;
    e.radius = d->radius;
    e.atkTimer = 1.0;
    e.burnTickAt = 0;
    e.slowFactor = 0.35;
    e.titleName = d->name;
    e.position = pos;
    [self buildEnemyVisual:e];
    [self.worldNode addChild:e];
    [self.enemies addObject:e];
    [self spawnEffectAt:pos];
}

- (void)updateProjectiles:(double)dt {
    double W = self.size.width, H = self.size.height;
    for (NSInteger i = (NSInteger)self.projectiles.count - 1; i >= 0; i--) {
        ProjectileNode *p = self.projectiles[(NSUInteger)i];
        p.position = CGPointMake(p.position.x + p.vel.dx * dt, p.position.y + p.vel.dy * dt);
        p.remainLife -= dt;
        BOOL dead = NO;
        double dx = self.player.position.x - p.position.x;
        double dy = self.player.position.y - p.position.y;
        if (hypot(dx, dy) < 20) {
            [self damagePlayer:p.damage];
            dead = YES;
        }
        if (p.remainLife <= 0 || p.position.x < -60 || p.position.x > W + 60
            || p.position.y < -60 || p.position.y > H + 60) {
            dead = YES;
        }
        if (dead) {
            [self.projectiles removeObjectAtIndex:(NSUInteger)i];
            [p removeFromParent];
        }
    }
}

- (void)fireEnemyProjectileFrom:(CGPoint)pos dirX:(double)dx dirY:(double)dy
                         damage:(double)dmg speed:(double)speed {
    double len = hypot(dx, dy);
    if (len < 0.001) { dx = 1; dy = 0; len = 1; }
    ProjectileNode *p = [[ProjectileNode alloc] init];
    SKShapeNode *core = USCircleNode(6, USC(190, 240, 170, 0.95), USC(120, 200, 140, 0.9), 2);
    [p addChild:core];
    p.position = pos;
    p.vel = CGVectorMake(dx / len * speed, dy / len * speed);
    p.damage = dmg;
    p.remainLife = 4.0;
    p.zPosition = 40;
    [self.worldNode addChild:p];
    [self.projectiles addObject:p];
}

- (void)updateWaveFlow:(double)dt {
    if (self.viewState != USViewStateBattle) return;
    if (self.enemies.count == 0) {
        if (self.waveIndex + 1 < (NSInteger)self.wavePlan.count) {
            self.nextWaveIn -= dt;
            if (self.nextWaveIn <= 0) [self spawnNextWave];
        } else if (!self.clearScheduled && self.waveIndex >= 0) {
            self.clearScheduled = YES;
            self.clearTimer = 1.0;
        }
    }
    if (self.clearScheduled) {
        self.clearTimer -= dt;
        if (self.clearTimer <= 0) {
            self.clearScheduled = NO;
            [self stageCleared];
        }
    }
}

#pragma mark 战斗结算

- (EnemyNode *)nearestEnemyWithin:(double)R {
    EnemyNode *best = nil;
    double bestD = R;
    for (EnemyNode *e in self.enemies) {
        double d = hypot(e.position.x - self.player.position.x,
                         e.position.y - self.player.position.y) - e.radius;
        if (d < bestD) { bestD = d; best = e; }
    }
    return best;
}

- (BOOL)enemyInRange:(EnemyNode *)e radius:(double)R {
    return hypot(e.position.x - self.player.position.x,
                 e.position.y - self.player.position.y) <= R + e.radius;
}

- (void)playerAttack:(EnemyNode *)e {
    double raw = [self.model atk] * (0.9 + 0.2 * ((double)arc4random_uniform(1000) / 1000.0));
    [self dealDamageToEnemy:e amount:raw];
    // 挥刀动画
    [self.weaponNode removeAllActions];
    self.weaponNode.zRotation = -0.6;
    SKAction *swing = [SKAction sequence:@[
        [SKAction rotateToAngle:1.0 duration:0.06],
        [SKAction rotateToAngle:-0.8 duration:0.10],
        [SKAction rotateToAngle:-0.6 duration:0.14]
    ]];
    [self.weaponNode runAction:swing];
    // 转向目标
    double dx = e.position.x - self.player.position.x;
    double dy = e.position.y - self.player.position.y;
    double d = hypot(dx, dy);
    if (d > 0.001) { self.aimX = dx / d; self.aimY = dy / d; }
}

- (void)dealDamageToEnemy:(EnemyNode *)e amount:(double)raw {
    double now = self.nowTime;
    double mult = 1.0;
    if (now < e.sunderUntil) mult *= 1.4;      // 穿刺破甲 → 易伤
    if (now < e.petrifyUntil) mult *= 1.25;    // 石化易伤
    double dmg = MAX(1.0, raw * mult - e.defStat);
    e.hp -= dmg;
    e.flashUntil = now + 0.12;
    [self floatText:[NSString stringWithFormat:@"%.0f", dmg]
                  at:CGPointMake(e.position.x, e.position.y + e.radius + 12)
               color:USC(255, 230, 150, 1) size:13];
    if (e.hp <= 0) [self killEnemy:e];
}

- (void)killEnemy:(EnemyNode *)e {
    if (![self.enemies containsObject:e]) return;
    [self.enemies removeObject:e];

    // 奖励: 经验/金币/材料 (极限模式翻倍)
    const USEnemyDef *d = &kEnemyDefs[e.type];
    double expGain = d->exp * (1.0 + 0.35 * (self.curStage - 1));
    double goldGain = d->gold * (1.0 + 0.30 * (self.curStage - 1));
    if (self.extremeMode) { expGain *= 2.0; goldGain *= 2.0; }
    expGain = floor(expGain);
    goldGain = floor(goldGain);
    self.model.gold += (NSInteger)goldGain;
    NSInteger gained = [self.model gainExp:expGain];

    NSInteger soul = 0, iron = 0, jade = 0;
    switch (e.type) {
        case USEnemyWraith:
        case USEnemySoldier:
            if (arc4random_uniform(100) < 55) soul = 1;
            break;
        case USEnemyArcher:
            if (arc4random_uniform(100) < 40) soul = 1;
            break;
        case USEnemyElite:
            soul = 1 + (arc4random_uniform(100) < 30 ? 1 : 0);
            if (arc4random_uniform(100) < 45) iron = 1;
            if (arc4random_uniform(100) < 12) jade = 1;
            break;
        case USEnemyBoss:
            soul = 3;
            iron = 2;
            if (arc4random_uniform(100) < 55) jade = 1;
            break;
        default:
            break;
    }
    if (self.extremeMode) {
        if (soul > 0 && arc4random_uniform(100) < 25) soul += 1;
        if (iron > 0 && arc4random_uniform(100) < 25) iron += 1;
    }
    self.model.soulMat += soul;
    self.model.ironMat += iron;
    self.model.jadeMat += jade;

    // 浮动奖励文字
    NSMutableString *reward = [NSMutableString stringWithFormat:@"+%ld金 +%ld验", (long)goldGain, (long)expGain];
    if (soul > 0) [reward appendFormat:@" 魂%ld", (long)soul];
    if (iron > 0) [reward appendFormat:@" 铁%ld", (long)iron];
    if (jade > 0) [reward appendFormat:@" 玉%ld", (long)jade];
    [self floatText:reward at:CGPointMake(e.position.x, e.position.y + 6)
              color:USC(240, 210, 130, 1) size:11];

    [self handleLevelUps:gained];
    [self deathEffectAt:e.position color:e.baseFillColor ?: USC(150, 150, 160, 1)];

    if (e.type == USEnemyBoss) {
        self.bossEnemy = nil;
        self.bossBarNode.hidden = YES;
    }
    [e removeFromParent];
}

- (void)handleLevelUps:(NSInteger)gained {
    if (gained <= 0) return;
    self.playerHp = [self.model maxHp];   // 升级回血
    NSMutableString *unlocks = [NSMutableString string];
    for (NSInteger i = 0; i < USSkillCount; i++) {
        const USSkillDef *sd = &kSkillDefs[i];
        if (sd->unlockLevel > self.model.level - gained && sd->unlockLevel <= self.model.level) {
            [unlocks appendFormat:@"「%@」 ", sd->name];
        }
    }
    if (unlocks.length > 0) {
        [self toast:[NSString stringWithFormat:@"技能解锁: %@ (数字键释放)", unlocks]];
    } else {
        [self toast:[NSString stringWithFormat:@"升级！夏侯惇达到 Lv.%ld", (long)self.model.level]];
    }
}

- (void)damagePlayer:(double)raw {
    if (self.viewState != USViewStateBattle) return;
    double dmg = MAX(1.0, raw - [self.model def] * 0.5);
    self.playerHp -= dmg;
    self.playerFlashUntil = self.nowTime + 0.15;
    [self floatText:[NSString stringWithFormat:@"-%.0f", dmg]
                  at:CGPointMake(self.player.position.x, self.player.position.y + 34)
               color:USC(255, 90, 90, 1) size:12];
    [self shakeScreen:0.12];
    if (self.playerHp <= 0) {
        self.playerHp = 0;
        [self playerDie];
    }
}

- (void)playerDie {
    [self clearProjectiles];
    [self showDefeat];
}

- (void)stageCleared {
    if (self.viewState != USViewStateBattle) return;
    NSInteger n = self.curStage;

    // 通关奖励
    double goldBonus = 30 + 12 * n;
    double expBonus = 40 + 22 * n;
    if (self.extremeMode) { goldBonus *= 2; expBonus *= 2; }
    self.model.gold += (NSInteger)goldBonus;
    NSInteger gained = [self.model gainExp:expBonus];
    [self handleLevelUps:gained];

    // 进度推进
    if (self.extremeMode) {
        self.model.extremeStage = MAX(self.model.extremeStage, MIN(n + 1, kTotalStages));
    } else {
        self.model.stage = MAX(self.model.stage, MIN(n + 1, kTotalStages));
        self.model.bestStage = MAX(self.model.bestStage, n);
        if (n >= kExtremeUnlock && !self.model.extremeUnlocked) {
            self.model.extremeUnlocked = YES;
            self.pendingExtremeToast = YES;
        }
    }
    [self.model saveToDefaults];

    [self showVictory];

    if (self.pendingExtremeToast) {
        self.pendingExtremeToast = NO;
        [self toast:@"极限模式已解锁！返回标题即可挑战"];
    }
}

#pragma mark 技能释放

- (void)tryUseSkill:(NSInteger)idx {
    if (self.viewState != USViewStateBattle) return;
    if (idx < 0 || idx >= USSkillCount) return;
    const USSkillDef *sd = &kSkillDefs[idx];
    if (self.model.level < sd->unlockLevel) {
        [self toast:[NSString stringWithFormat:@"「%@」需等级 %ld 解锁", sd->name, (long)sd->unlockLevel]];
        return;
    }
    if (_skillCdLeft[idx] > 0) return;

    // 石化需要目标, 无目标不进入冷却
    if (idx == USSkillPetrify && ![self nearestEnemyWithin:180]) {
        [self toast:@"附近没有可石化的敌人"];
        return;
    }
    _skillCdLeft[idx] = sd->cooldown;

    CGPoint pp = self.player.position;
    double now = self.nowTime;

    switch (idx) {
        case USSkillSweep: {   // 横扫 AoE
            double R = 135;
            [self ringEffectAt:pp radius:R color:USSkillColor(USSkillSweep) duration:0.35];
            for (EnemyNode *e in [self.enemies copy]) {
                if ([self enemyInRange:e radius:R]) {
                    [self dealDamageToEnemy:e amount:[self.model atk] * 1.6];
                    [self knockEnemy:e awayFrom:pp impulse:120];
                }
            }
            break;
        }
        case USSkillBurn: {    // 灼烧 DoT
            double R = 150;
            [self ringEffectAt:pp radius:R color:USSkillColor(USSkillBurn) duration:0.4];
            [self flameEffectAt:pp];
            for (EnemyNode *e in [self.enemies copy]) {
                if ([self enemyInRange:e radius:R]) {
                    [self dealDamageToEnemy:e amount:[self.model atk] * 0.35];
                    e.burnUntil = now + 5.0;
                    e.burnDps = [self.model atk] * 0.55;
                    e.burnTickAt = now + 0.5;
                }
            }
            break;
        }
        case USSkillHeal: {    // 治疗
            double amount = [self.model maxHp] * 0.30 + 20;
            self.playerHp = MIN([self.model maxHp], self.playerHp + amount);
            [self ringEffectAt:pp radius:70 color:USSkillColor(USSkillHeal) duration:0.45];
            [self floatText:[NSString stringWithFormat:@"+%.0f", amount]
                          at:CGPointMake(pp.x, pp.y + 40)
                       color:USC(120, 255, 150, 1) size:15];
            break;
        }
        case USSkillFreeze: {  // 冰冻 减速
            double R = 145;
            [self ringEffectAt:pp radius:R color:USSkillColor(USSkillFreeze) duration:0.4];
            for (EnemyNode *e in [self.enemies copy]) {
                if ([self enemyInRange:e radius:R]) {
                    [self dealDamageToEnemy:e amount:[self.model atk] * 0.2];
                    e.slowUntil = now + 3.0;
                    e.slowFactor = 0.35;
                }
            }
            break;
        }
        case USSkillShock: {   // 震荡 眩晕+击退
            double R = 145;
            [self ringEffectAt:pp radius:R color:USSkillColor(USSkillShock) duration:0.35];
            [self shakeScreen:0.2];
            for (EnemyNode *e in [self.enemies copy]) {
                if ([self enemyInRange:e radius:R]) {
                    [self dealDamageToEnemy:e amount:[self.model atk] * 1.0];
                    e.stunUntil = now + 1.6;
                    [self knockEnemy:e awayFrom:pp impulse:260];
                }
            }
            break;
        }
        case USSkillPierce: {  // 穿刺 直线+破甲
            double dirX = self.aimX, dirY = self.aimY;
            EnemyNode *t = [self nearestEnemyWithin:460];
            if (t) {
                double dx = t.position.x - pp.x;
                double dy = t.position.y - pp.y;
                double d = hypot(dx, dy);
                if (d > 0.001) { dirX = dx / d; dirY = dy / d; }
            }
            double L = 430;
            [self beamEffectFrom:pp dirX:dirX dirY:dirY length:L];
            for (EnemyNode *e in [self.enemies copy]) {
                double ex = e.position.x - pp.x;
                double ey = e.position.y - pp.y;
                double proj = ex * dirX + ey * dirY;
                if (proj < 0 || proj > L) continue;
                double perp = fabs(ex * (-dirY) + ey * dirX);
                if (perp <= 30 + e.radius) {
                    [self dealDamageToEnemy:e amount:[self.model atk] * 1.35];
                    e.sunderUntil = now + 5.0;   // 破甲易伤
                    [self floatText:@"破甲" at:CGPointMake(e.position.x, e.position.y + e.radius + 24)
                              color:USC(200, 150, 255, 1) size:11];
                }
            }
            break;
        }
        case USSkillPetrify: { // 石化 定身
            EnemyNode *t = [self nearestEnemyWithin:180];
            if (t) {
                t.petrifyUntil = now + 2.2;
                [self ringEffectAt:t.position radius:t.radius + 14
                              color:USSkillColor(USSkillPetrify) duration:0.4];
                [self floatText:@"石化!" at:CGPointMake(t.position.x, t.position.y + t.radius + 24)
                          color:USC(200, 200, 210, 1) size:12];
            }
            break;
        }
        default:
            break;
    }
}

- (void)knockEnemy:(EnemyNode *)e awayFrom:(CGPoint)from impulse:(double)impulse {
    double dx = e.position.x - from.x;
    double dy = e.position.y - from.y;
    double d = hypot(dx, dy);
    if (d < 0.001) { dx = 1; dy = 0; d = 1; }
    e.knockX = dx / d * impulse * 4;
    e.knockY = dy / d * impulse * 4;
}

#pragma mark HUD 刷新

- (void)updateHUD {
    double maxHp = [self.model maxHp];
    self.playerHp = MIN(self.playerHp, maxHp);
    double frac = MAX(0.0, self.playerHp / maxHp);
    self.hpFill.xScale = MAX(0.0001, frac);
    self.hpLabel.text = [NSString stringWithFormat:@"%.0f / %.0f", self.playerHp, maxHp];

    self.expFill.xScale = MAX(0.0001, MIN(1.0, self.model.exp / [self.model expNeed]));
    self.lvLabel.text = [NSString stringWithFormat:@"夏侯惇 Lv.%ld", (long)self.model.level];
    self.goldLabel.text = [NSString stringWithFormat:@"%ld", (long)self.model.gold];
    self.matLabel.text = [NSString stringWithFormat:@"魂%ld 铁%ld 玉%ld",
                          (long)self.model.soulMat, (long)self.model.ironMat, (long)self.model.jadeMat];

    NSMutableString *stageText = [NSMutableString stringWithFormat:@"第 %ld 关", (long)self.curStage];
    if (self.curStage % kBossStageStep == 0) [stageText appendString:@" · BOSS"];
    if (self.extremeMode) [stageText appendString:@" · 极限"];
    self.stageLabel.text = stageText;

    if (self.bossEnemy && self.bossEnemy.hp > 0 && [self.enemies containsObject:self.bossEnemy]) {
        self.bossBarNode.hidden = NO;
        double f = MAX(0.0, self.bossEnemy.hp / self.bossEnemy.maxHp);
        self.bossHpFill.xScale = MAX(0.0001, f);
    } else {
        self.bossBarNode.hidden = YES;
    }

    [self updateSkillButtons];
}

- (void)updateSkillButtons {
    for (USSkillButton *b in self.skillButtons) {
        NSInteger i = (NSInteger)b.skillIndex;
        const USSkillDef *sd = &kSkillDefs[i];
        BOOL locked = self.model.level < sd->unlockLevel;
        double cd = _skillCdLeft[i];
        b.glyph.hidden = locked;
        b.lockLabel.hidden = !locked;
        if (locked) {
            b.lockLabel.text = [NSString stringWithFormat:@"Lv%ld", (long)sd->unlockLevel];
        }
        b.bg.strokeColor = locked ? USC(70, 76, 96, 1) : USSkillColor(i);
        double maskAlpha = locked ? 0.72 : (cd > 0.05 ? 0.55 * (cd / sd->cooldown) : 0.0);
        b.cdMask.alpha = maskAlpha;
        b.cdLabel.text = (!locked && cd > 0.05) ? [NSString stringWithFormat:@"%.1f", cd] : @"";
    }
}

#pragma mark 特效

- (void)ringEffectAt:(CGPoint)pos radius:(double)r color:(UIColor *)c duration:(double)d {
    SKShapeNode *ring = USCircleNode(r, [UIColor clearColor], c, 4);
    ring.position = pos;
    ring.zPosition = 60;
    ring.alpha = 0.9;
    [self.worldNode addChild:ring];
    SKAction *anim = [SKAction customActionWithDuration:d actionBlock:^(SKNode *node, CGFloat t) {
        CGFloat pr = (d > 0) ? (CGFloat)(t / d) : 1.0;
        ring.xScale = 0.3 + 0.9 * pr;
        ring.yScale = ring.xScale;
        ring.alpha = 0.9 * (1.0 - pr);
    }];
    [ring runAction:[SKAction sequence:@[anim, [SKAction runBlock:^{ [ring removeFromParent]; }]]]];
}

- (void)beamEffectFrom:(CGPoint)origin dirX:(double)dx dirY:(double)dy length:(double)L {
    double angle = atan2(dy, dx);
    SKShapeNode *beam = USRectNode(CGSizeMake(L, 12), USC(190, 140, 255, 0.75));
    beam.position = CGPointMake(origin.x + dx * L / 2, origin.y + dy * L / 2);
    beam.zRotation = angle;
    beam.zPosition = 58;
    [self.worldNode addChild:beam];
    SKAction *anim = [SKAction customActionWithDuration:0.28 actionBlock:^(SKNode *node, CGFloat t) {
        beam.alpha = 0.75 * (1.0 - t / 0.28);
        beam.yScale = MAX(0.05, 1.0 - t / 0.28);
    }];
    [beam runAction:[SKAction sequence:@[anim, [SKAction runBlock:^{ [beam removeFromParent]; }]]]];
}

- (void)flameEffectAt:(CGPoint)pos {
    for (NSInteger i = 0; i < 8; i++) {
        SKShapeNode *f = USCircleNode(3 + arc4random_uniform(4),
                                      USC(255, 140 + arc4random_uniform(80), 40, 0.9), nil, 0);
        f.position = CGPointMake(pos.x + (arc4random_uniform(120) - 60),
                                 pos.y + (arc4random_uniform(80) - 40));
        f.zPosition = 56;
        [self.worldNode addChild:f];
        CGPoint from = f.position;
        SKAction *anim = [SKAction customActionWithDuration:0.6 actionBlock:^(SKNode *node, CGFloat t) {
            CGFloat pr = t / 0.6;
            f.position = CGPointMake(from.x, from.y + 46 * pr);
            f.alpha = 0.9 * (1.0 - pr);
        }];
        [f runAction:[SKAction sequence:@[anim, [SKAction runBlock:^{ [f removeFromParent]; }]]]];
    }
}

- (void)spawnEffectAt:(CGPoint)pos {
    SKShapeNode *ring = USCircleNode(26, [UIColor clearColor], USC(160, 220, 180, 0.9), 2);
    ring.position = pos;
    ring.zPosition = 55;
    [self.worldNode addChild:ring];
    SKAction *anim = [SKAction customActionWithDuration:0.4 actionBlock:^(SKNode *node, CGFloat t) {
        CGFloat pr = t / 0.4;
        ring.xScale = 0.4 + pr;
        ring.yScale = ring.xScale;
        ring.alpha = 0.9 * (1.0 - pr);
    }];
    [ring runAction:[SKAction sequence:@[anim, [SKAction runBlock:^{ [ring removeFromParent]; }]]]];
}

- (void)deathEffectAt:(CGPoint)pos color:(UIColor *)c {
    for (NSInteger i = 0; i < 6; i++) {
        SKShapeNode *p = USCircleNode(3 + arc4random_uniform(3), c, nil, 0);
        p.position = pos;
        p.zPosition = 55;
        p.alpha = 0.9;
        [self.worldNode addChild:p];
        CGPoint from = pos;
        double ang = arc4random_uniform(628) / 100.0;
        double dist = 30 + arc4random_uniform(30);
        CGPoint to = CGPointMake(pos.x + cos(ang) * dist, pos.y + sin(ang) * dist);
        SKAction *anim = [SKAction customActionWithDuration:0.5 actionBlock:^(SKNode *node, CGFloat t) {
            CGFloat pr = t / 0.5;
            p.position = CGPointMake(from.x + (to.x - from.x) * pr, from.y + (to.y - from.y) * pr);
            p.alpha = 0.9 * (1.0 - pr);
        }];
        [p runAction:[SKAction sequence:@[anim, [SKAction runBlock:^{ [p removeFromParent]; }]]]];
    }
}

- (void)floatText:(NSString *)text at:(CGPoint)pos color:(UIColor *)c size:(CGFloat)size {
    SKLabelNode *l = USLabel(text, size, c);
    l.position = pos;
    l.zPosition = 90;
    CGPoint from = pos;
    [self.worldNode addChild:l];
    SKAction *anim = [SKAction customActionWithDuration:0.9 actionBlock:^(SKNode *node, CGFloat t) {
        CGFloat pr = t / 0.9;
        l.position = CGPointMake(from.x, from.y + 48 * pr);
        l.alpha = pr < 0.6 ? 1.0 : (1.0 - pr) / 0.4;
    }];
    [l runAction:[SKAction sequence:@[anim, [SKAction runBlock:^{ [l removeFromParent]; }]]]];
}

- (void)refreshEnemyVisual:(EnemyNode *)e now:(double)now {
    UIColor *c = e.baseFillColor;
    if (now < e.petrifyUntil) {
        c = USC(125, 125, 132, 1);                       // 石化
    } else if (now < e.slowUntil) {
        c = USMix(c, USC(120, 190, 255, 1), 0.55);       // 冰冻
    } else if (now < e.burnUntil) {
        double fl = 0.5 + 0.5 * sinf((float)(now * 18.0));
        c = USMix(c, USC(255, 120, 30, 1), 0.35 + 0.3 * fl);  // 灼烧
    }
    if (e.enraged) c = USMix(c, USC(255, 40, 40, 1), 0.30);
    if (e.charging) c = USMix(c, USC(255, 60, 60, 1), 0.5);
    if (now < e.flashUntil) c = USMix(c, [UIColor whiteColor], 0.7);
    e.body.fillColor = c;
}

- (void)shakeScreen:(double)duration {
    self.shakeUntil = self.nowTime + duration;
}

#pragma mark 胜利 / 战败

- (void)showVictory {
    self.viewState = USViewStateVictory;
    [self clearOverlay];
    self.hudNode.hidden = YES;
    self.bossBarNode.hidden = YES;

    double W = self.size.width, H = self.size.height;
    [self.overlayNode addChild:[self dimLayer]];

    BOOL isBoss = (self.curStage % kBossStageStep == 0);
    SKLabelNode *t = USLabel(isBoss ? @"讨 伐 成 功 !" : @"关 卡 通 过 !", 32, USC(240, 210, 130, 1));
    t.position = CGPointMake(W / 2, H * 0.72);
    [self.overlayNode addChild:t];

    NSString *sub = [NSString stringWithFormat:@"第 %ld 关%@ 已攻克",
                     (long)self.curStage, self.extremeMode ? @"(极限)" : @""];
    SKLabelNode *s = USLabel(sub, 15, USC(200, 208, 230, 1));
    s.position = CGPointMake(W / 2, H * 0.65);
    [self.overlayNode addChild:s];

    if (!self.extremeMode && self.curStage >= kTotalStages) {
        SKLabelNode *g = USLabel(@"主线九十章尽数踏破，幽冥荡平！", 13, USC(255, 160, 120, 1));
        g.position = CGPointMake(W / 2, H * 0.60);
        [self.overlayNode addChild:g];
    }

    double by = H * 0.44;
    if (self.curStage < kTotalStages) {
        [self menuButtonWithTitle:@"下 一 关" centerX:W / 2 centerY:by width:220 height:46 fontSize:17
                          handler:^{ [self startStage:self.curStage + 1 extreme:self.extremeMode]; }];
    }
    [self menuButtonWithTitle:@"整 备 装 备" centerX:W / 2 centerY:by - 60 width:220 height:46 fontSize:17
                      handler:^{ [self openEquipment]; }];
    [self menuButtonWithTitle:@"返 回 标 题" centerX:W / 2 centerY:by - 120 width:220 height:46 fontSize:17
                      handler:^{ [self showTitle]; }];
}

- (void)showDefeat {
    self.viewState = USViewStateDefeat;
    [self clearOverlay];
    self.hudNode.hidden = YES;
    self.bossBarNode.hidden = YES;

    double W = self.size.width, H = self.size.height;
    [self.overlayNode addChild:[self dimLayer]];

    SKLabelNode *t = USLabel(@"战 败", 40, USC(212, 62, 62, 1));
    t.position = CGPointMake(W / 2, H * 0.70);
    [self.overlayNode addChild:t];
    SKLabelNode *s = USLabel([NSString stringWithFormat:@"夏侯惇倒在了第 %ld 关…", (long)self.curStage],
                             14, USC(190, 198, 220, 1));
    s.position = CGPointMake(W / 2, H * 0.62);
    [self.overlayNode addChild:s];

    [self menuButtonWithTitle:@"重 整 旗 鼓" centerX:W / 2 centerY:H * 0.44 width:220 height:46 fontSize:17
                      handler:^{ [self startStage:self.curStage extreme:self.extremeMode]; }];
    [self menuButtonWithTitle:@"返 回 标 题" centerX:W / 2 centerY:H * 0.44 - 60 width:220 height:46 fontSize:17
                      handler:^{ [self showTitle]; }];
}

#pragma mark 装备打造 / 强化

- (void)openEquipment {
    self.equipReturnState = self.viewState;
    self.viewState = USViewStateEquip;
    [self buildEquipmentPanel];
}

- (void)buildEquipmentPanel {
    [self clearOverlay];
    self.hudNode.hidden = YES;
    self.bossBarNode.hidden = YES;

    double W = self.size.width, H = self.size.height;
    [self.overlayNode addChild:[self dimLayer]];

    SKLabelNode *t = USLabel(@"打 造 装 备", 24, USC(230, 205, 140, 1));
    t.position = CGPointMake(W / 2, H * 0.90);
    [self.overlayNode addChild:t];

    SKLabelNode *res = USLabel([NSString stringWithFormat:@"金币 %ld ｜ 怨魂 %ld · 玄铁 %ld · 血玉 %ld",
                                (long)self.model.gold, (long)self.model.soulMat,
                                (long)self.model.ironMat, (long)self.model.jadeMat],
                               12, USC(200, 210, 180, 1));
    res.position = CGPointMake(W / 2, H * 0.90 - 28);
    [self.overlayNode addChild:res];

    SKLabelNode *stats = USLabel([NSString stringWithFormat:@"夏侯惇  攻击 %.0f · 防御 %.0f · 生命 %.0f",
                                  [self.model atk], [self.model def], [self.model maxHp]],
                                 12, USC(170, 190, 230, 1));
    stats.position = CGPointMake(W / 2, H * 0.90 - 50);
    [self.overlayNode addChild:stats];

    double panelW = MIN(520, W - 24);
    double rowY = H * 0.90 - 112;
    for (NSInteger s = 0; s < 3; s++) {
        NSInteger slot = s;
        NSInteger lvl = [self.model levelOfSlot:slot];
        NSDictionary *cost = [self.model nextLevelCostForSlot:slot];

        SKShapeNode *rowBg = USRectNode(CGSizeMake(panelW, 96), USC(16, 20, 34, 0.72));
        rowBg.position = CGPointMake(W / 2, rowY);
        rowBg.strokeColor = USC(70, 84, 120, 0.6);
        rowBg.lineWidth = 1;
        [self.overlayNode addChild:rowBg];

        SKNode *icon = [self slotIcon:slot];
        icon.position = CGPointMake(W / 2 - panelW / 2 + 34, rowY);
        [self.overlayNode addChild:icon];

        double tx = W / 2 - panelW / 2 + 64;
        SKLabelNode *l1 = USLabel(lvl == 0 ? [NSString stringWithFormat:@"%@ · 未打造", USSlotName(slot)]
                                           : [NSString stringWithFormat:@"%@ · Lv.%ld", USSlotName(slot), (long)lvl],
                                  15, lvl == 0 ? USC(150, 156, 176, 1) : USC(230, 235, 250, 1));
        l1.horizontalAlignmentMode = SKLabelHorizontalAlignmentModeLeft;
        l1.position = CGPointMake(tx, rowY + 26);
        [self.overlayNode addChild:l1];

        SKLabelNode *l2 = USLabel([self slotEffectSummary:slot currentLevel:lvl], 11, USC(170, 180, 205, 1));
        l2.horizontalAlignmentMode = SKLabelHorizontalAlignmentModeLeft;
        l2.position = CGPointMake(tx, rowY + 4);
        [self.overlayNode addChild:l2];

        SKLabelNode *l3 = USLabel(cost ? [self costTextForSlot:slot] : @"已达最高强化 (+10)",
                                  11, cost ? USC(220, 200, 140, 1) : USC(140, 150, 130, 1));
        l3.horizontalAlignmentMode = SKLabelHorizontalAlignmentModeLeft;
        l3.position = CGPointMake(tx, rowY - 20);
        [self.overlayNode addChild:l3];

        if (cost) {
            NSString *btitle = (lvl == 0) ? @"打 造" : @"强 化";
            [self menuButtonWithTitle:btitle centerX:W / 2 + panelW / 2 - 60 centerY:rowY
                                width:88 height:36 fontSize:15
                              handler:^{
                NSDictionary *c2 = [self.model nextLevelCostForSlot:slot];
                if (!c2) return;
                if (![self.model canAfford:c2]) {
                    [self toast:@"金币或材料不足"];
                    return;
                }
                [self.model spend:c2];
                [self.model setLevelOfSlot:slot value:lvl + 1];
                [self.model saveToDefaults];
                [self toast:(lvl == 0) ? @"打造成功！"
                                       : [NSString stringWithFormat:@"强化成功 → +%ld", (long)(lvl + 1)]];
                [self buildEquipmentPanel];
            }];
        }
        rowY -= 108;
    }

    [self menuButtonWithTitle:@"返 回" centerX:W / 2 centerY:MAX(70, H * 0.12) width:160 height:44 fontSize:16
                      handler:^{
        if (self.equipReturnState == USViewStateVictory) {
            [self showVictory];
        } else {
            [self showTitle];
        }
    }];
}

- (SKNode *)slotIcon:(NSInteger)slot {
    SKNode *n = [SKNode node];
    if (slot == 0) {
        SKShapeNode *blade = USRectNode(CGSizeMake(30, 5), USC(196, 206, 222, 1));
        blade.zRotation = -0.6;
        [n addChild:blade];
        SKShapeNode *guard = USCircleNode(4, USC(210, 170, 80, 1), nil, 0);
        guard.position = CGPointMake(-8, -6);
        [n addChild:guard];
    } else if (slot == 1) {
        SKShapeNode *shield = USCircleNode(1, USC(96, 128, 190, 1), USC(150, 180, 230, 1), 2);
        shield.xScale = 11;
        shield.yScale = 14;
        [n addChild:shield];
    } else {
        SKShapeNode *t = USCircleNode(10, USC(90, 200, 150, 1), USC(160, 240, 200, 1), 2);
        [n addChild:t];
        SKShapeNode *hole = USCircleNode(3, USC(20, 40, 32, 1), nil, 0);
        [n addChild:hole];
    }
    return n;
}

- (NSString *)slotEffectSummary:(NSInteger)slot currentLevel:(NSInteger)lvl {
    switch (slot) {
        case 0:
            return [NSString stringWithFormat:@"每级 攻击+11 ｜ 当前 攻击+%.0f", 11.0 * lvl];
        case 1:
            return [NSString stringWithFormat:@"每级 防御+4 · 生命+30 ｜ 当前 防御+%.0f 生命+%.0f",
                    4.0 * lvl, 30.0 * lvl];
        default:
            return [NSString stringWithFormat:@"每级 生命+40 · 攻击+3 ｜ 当前 生命+%.0f 攻击+%.0f",
                    40.0 * lvl, 3.0 * lvl];
    }
}

- (NSString *)costTextForSlot:(NSInteger)slot {
    NSDictionary *c = [self.model nextLevelCostForSlot:slot];
    if (!c) return @"已达最高强化 (+10)";
    NSMutableArray *parts = [NSMutableArray array];
    if ([c[@"gold"] integerValue] > 0) [parts addObject:[NSString stringWithFormat:@"金%ld", (long)[c[@"gold"] integerValue]]];
    if ([c[@"iron"] integerValue] > 0) [parts addObject:[NSString stringWithFormat:@"玄铁%ld", (long)[c[@"iron"] integerValue]]];
    if ([c[@"soul"] integerValue] > 0) [parts addObject:[NSString stringWithFormat:@"怨魂%ld", (long)[c[@"soul"] integerValue]]];
    if ([c[@"jade"] integerValue] > 0) [parts addObject:[NSString stringWithFormat:@"血玉%ld", (long)[c[@"jade"] integerValue]]];
    return [NSString stringWithFormat:@"消耗: %@", [parts componentsJoinedByString:@"  "]];
}

#pragma mark 触摸 — 点触/拖动移动 + 技能按钮

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    UITouch *t = touches.anyObject;
    if (!t) return;
    CGPoint p = [t locationInNode:self];
    if (self.viewState == USViewStateBattle) {
        // 技能按钮
        for (USSkillButton *b in self.skillButtons) {
            double dx = p.x - b.position.x;
            double dy = p.y - b.position.y;
            double rr = b.radius + 10;
            if (dx * dx + dy * dy <= rr * rr) {
                [self tryUseSkill:b.skillIndex];
                return;
            }
        }
        if ([self handleMenuTouch:p]) return;
        // 设定移动目标
        self.moveTarget = p;
        self.hasMoveTarget = YES;
    } else {
        [self handleMenuTouch:p];
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    if (self.viewState != USViewStateBattle) return;
    UITouch *t = touches.anyObject;
    if (!t) return;
    self.moveTarget = [t locationInNode:self];
    self.hasMoveTarget = YES;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)touches;
    (void)event;
    self.hasMoveTarget = NO;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)touches;
    (void)event;
    self.hasMoveTarget = NO;
}

#pragma mark 硬件数字键 1-7 → 技能

- (void)handleKeyPresses:(NSSet<UIPress *> *)presses {
    for (UIPress *press in presses) {
        id key = press.key;   // 硬件键盘按键 (UIKey, iOS 9+)
        if (!key) continue;
        if (USIsAtLeastiOS134()) {
            NSString *chars = [key characters];
            if (chars.length == 1) {
                unichar c = [chars characterAtIndex:0];
                if (c >= '1' && c <= '7') {
                    [self tryUseSkill:(c - '1')];
                }
            }
        }
    }
}

@end

#pragma mark - 游戏控制器

@interface GameViewController : UIViewController
@end

@implementation GameViewController

- (void)loadView {
    SKView *skView = [[SKView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    skView.multipleTouchEnabled = YES;
    skView.ignoresSiblingOrder = YES;
    self.view = skView;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    GameScene *scene = [[GameScene alloc] initWithSize:self.view.bounds.size];
    scene.scaleMode = SKSceneScaleModeResizeFill;
    [(SKView *)self.view presentScene:scene];
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}

- (BOOL)shouldAutorotate {
    return NO;
}

// 硬件键盘数字键转发给场景
- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
    [super pressesBegan:presses withEvent:event];
    SKView *v = (SKView *)self.view;
    SKScene *s = v.scene;
    if ([s isKindOfClass:[GameScene class]]) {
        [(GameScene *)s handleKeyPresses:presses];
    }
}

@end

#pragma mark - AppDelegate 与入口

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    (void)application;
    (void)launchOptions;
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[GameViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    (void)application;
    USGameState *m = [USGameState shared];
    if (m.hasSave) [m saveToDefaults];
}

@end

int main(int argc, char *argv[]) {
    return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
}