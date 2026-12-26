import UIKit
import MetalKit

@main
final class App: UIResponder, UIApplicationDelegate {
    var window:UIWindow?
    func application(_ application:UIApplication,didFinishLaunchingWithOptions options:[UIApplication.LaunchOptionsKey:Any]?) -> Bool {
        let w = UIWindow(frame:UIScreen.main.bounds)
        w.rootViewController = StartupController()
        window = w
        w.makeKeyAndVisible()
        return true
    }
    func applicationWillResignActive(_ application:UIApplication){(window?.rootViewController as? GameController)?.pause(true)}
    func applicationDidBecomeActive(_ application:UIApplication){
        guard let game = window?.rootViewController as? GameController else {return}
        game.returnToApp()
        AdMobProvider.shared.prepare(from:game)
    }
    func applicationDidEnterBackground(_ application:UIApplication){
        (window?.rootViewController as? GameController)?.prepareReturnHome()
    }
}

final class StarBackground:UIView {
    override func draw(_ rect:CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else {return}
        let colors = [
            UIColor(red:0.12,green:0.20,blue:0.37,alpha:1).cgColor,
            UIColor(red:0.04,green:0.08,blue:0.18,alpha:1).cgColor
        ] as CFArray
        let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors,locations:[0,1])!
        c.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:0,y:bounds.height),options:[])
        var seed:UInt32 = 913
        func random()->CGFloat {
            seed = seed &* 1664525 &+ 1013904223
            return CGFloat(seed>>8)/16777216
        }
        for _ in 0..<Int(bounds.width*bounds.height/2600) {
            let p = CGPoint(x:random()*bounds.width,y:random()*bounds.height)
            let size = 0.8+random()*1.5
            c.setFillColor(UIColor(red:0.55,green:0.74,blue:1,alpha:0.14+random()*0.25).cgColor)
            c.fillEllipse(in:CGRect(x:p.x,y:p.y,width:size,height:size))
        }
    }
}

final class GameController:UIViewController, MTKViewDelegate {
    // Only the track annulus carries the tray recess. Keep the HUD and docks fixed.
    private static func boardImage()->UIImage {
        guard let board = UIImage(named:"Board") else {return UIImage()}
        let rect = CGRect(x:0,y:0,width:440,height:800)
        return UIGraphicsImageRenderer(size:rect.size).image { image in
            // Extract the controls and track from the old fixed-size backdrop.
            let cutouts = UIBezierPath(ovalIn:CGRect(x:1,y:53,width:438,height:438))
            cutouts.addClip()
            board.draw(in:rect)
            let c = image.cgContext
            c.translateBy(x:220,y:272)
            for r:CGFloat in [160,218] {
                c.addEllipse(in:CGRect(x:-r,y:-r,width:2*r,height:2*r))
            }
            c.clip(using:.evenOdd)
            c.scaleBy(x:-1,y:1)
            board.draw(in:rect.offsetBy(dx:-220,dy:-272))
        }
    }
    let background = UIImageView(image:GameController.boardImage())
    private let stars = StarBackground()
    let wheel = UIImageView(image:UIImage(named:"Wheel"))
    let board = Board()
    private let resultOverlay = ResultOverlay()
    private let pauseButton = GameMenuButton(symbol:"pause.fill",label:"Pause")
    private let settingsButton = GameMenuButton(symbol:"gearshape.fill",label:"Settings")
    private var menu:GameMenu?
    private let wallet = CoinWallet.shared
    private let coinButton = UIButton(type:.custom)
    private var rewardInProgress = false
    private var bonusClaimed = false
    private let hearts = Hearts()
    /// This run has taken a heart. Winning gives it back.
    private var heartTaken = false
    private var bonusAt:Float?
    private var bonusCoins = 0
    private var coinsLanded = 0
    /// A power tapped once, waiting for a second tap to buy it, or the armed giant.
    private var selectedPower:Power?
    private var selectedAt:Float = 0
    private var powerInProgress = false
    private var showHomeOnReturn = false
    private let progress = UserDefaults.standard
    private var cleared:Int {min(Campaign.count,max(0,progress.integer(forKey:"roadWins")))}
    private var current:Int {min(Campaign.count,cleared+1)}
    private var staged = false
    private var analyticsAttempt:LevelAttempt?
    private var attemptDifficulty = 0
    let surface: MTKView
    let t: Tuning
    lazy var feedback = Feedback(t)
    let renderer: SandRenderer

    init?(bundle:Bundle) {
        guard let url = bundle.url(forResource:"Level",withExtension:"json"),
              let data = try? Data(contentsOf:url),
              let tuning = try? JSONDecoder().decode(Tuning.self,from:data),
              let device = MTLCreateSystemDefaultDevice(),
              let renderer = try? SandRenderer(device:device) else {return nil}
        t = tuning
        surface = MTKView(frame:.zero,device:device)
        self.renderer = renderer
        super.init(nibName:nil,bundle:nil)
    }

    required init?(coder:NSCoder) {nil}

    var link:CADisplayLink!
    var g:Level {board.level}
    var last:Double = 0,acc:Double = 0
    var drag: Float?, turn:Float = 0
    var paused = false
    var popAt:Float = -1
    let demo = _isDebugAssertConfiguration() && ProcessInfo.processInfo.arguments.contains("-demo")
    var demoNext:Float = 1
    override var prefersStatusBarHidden:Bool {true}
    override func viewDidLoad(){
        super.viewDidLoad()
        view.backgroundColor = UIColor(red:0.068,green:0.106,blue:0.243,alpha:1)
        surface.delegate = self
        surface.isPaused = true;surface.isOpaque = false;surface.layer.isOpaque = false
        surface.clearColor = MTLClearColorMake(0,0,0,0)
        surface.backgroundColor = .clear
        wheel.layer.anchorPoint = CGPoint(x:0.5,y:272.0/800)
        board.isOpaque = false;board.backgroundColor = .clear
        stars.contentMode = .redraw
        for child in [stars,background,wheel,surface,board] as [UIView] {
            child.isUserInteractionEnabled = false;view.addSubview(child)
        }
        pauseButton.addAction(UIAction { [weak self] _ in self?.showMenu(.pause) },for:.touchUpInside)
        settingsButton.addAction(UIAction { [weak self] _ in self?.showMenu(.settings) },for:.touchUpInside)
        view.addSubview(pauseButton)
        view.addSubview(settingsButton)
        coinButton.accessibilityLabel = "Coins and shop"
        coinButton.addAction(UIAction { [weak self] _ in self?.showCoinShop() },for:.touchUpInside)
        view.addSubview(coinButton)
        resultOverlay.isHidden = true
        resultOverlay.onTap = { [weak self] point in self?.handleResultTap(point) }
        view.addSubview(resultOverlay)
        wallet.start()
        NotificationCenter.default.addObserver(self,selector:#selector(walletChanged),name:CoinWallet.didChange,object:nil)
        walletChanged()
        showHomeOnReturn = progress.bool(forKey:"hasOpenedCampaign") ||
            progress.object(forKey:"playLevel") != nil || cleared>0
        progress.set(true,forKey:"hasOpenedCampaign")
        reset(!progress.bool(forKey:"original"),number:current)
        #if LEVEL_JUMP
        // Test builds can open a level directly: -jumpLevel 95
        let jump = UserDefaults.standard.integer(forKey:"jumpLevel")
        if (1...Campaign.count).contains(jump) {
            reset(board.quick,number:jump)
            showHomeOnReturn = false
        }
        #endif
        link = CADisplayLink(target:self,selector:#selector(frame))
        link.preferredFramesPerSecond = 60;link.add(to:.main,forMode:.common)
    }
    override func viewDidAppear(_ animated:Bool){
        super.viewDidAppear(animated)
        showReturningHome()
    }

    func prepareReturnHome(){
        if let attempt = analyticsAttempt, !g.ended {
            SandAnalytics.shared.log("level_exit",attempt.metrics(g).merging(["reason":"background"]){_,new in new})
        }
        showHomeOnReturn = presentedViewController==nil && !rewardInProgress
    }

    func returnToApp(){
        showReturningHome()
        pause(false)
    }

    private func showReturningHome(){
        guard showHomeOnReturn, viewIfLoaded?.window != nil,
              UIApplication.shared.applicationState == .active else {return}
        if presentedViewController is JourneyController {
            showHomeOnReturn = false
            return
        }
        showHomeOnReturn = false
        openJourney()
    }

    private func openJourney(){
        guard presentedViewController==nil else {return}
        removeMenu()
        paused = true
        pause(true)
        SandAnalytics.shared.log("journey_view",["levels_cleared":cleared])
        let road = JourneyController()
        road.cleared = cleared
        road.playing = g.ended ? nil:g.number
        road.modalPresentationStyle = .fullScreen
        road.choose = { [weak self] number in
            guard let self else {return}
            if let number {self.reset(self.board.quick,number:number)}
            self.paused = false
            self.pause(false)
        }
        present(road,animated:false)
    }
    override func viewDidLayoutSubviews(){
        super.viewDidLayoutSubviews()
        let r = view.safeAreaLayoutGuide.layoutFrame
        stars.frame = view.bounds.insetBy(dx:-8,dy:-8)
        let k = min(r.width/440,(r.height-8)/Board.logicalHeight)
        let top = r.minY+4
        let controlSize = max(44,50*k)
        let controlY = top+30*k
        pauseButton.frame = CGRect(x:max(r.minX+6,r.midX-180*k-controlSize/2),
                                   y:max(r.minY+4,controlY-controlSize/2),width:controlSize,height:controlSize)
        settingsButton.frame = CGRect(x:min(r.maxX-6-controlSize,r.midX+181*k-controlSize/2),
                                      y:pauseButton.frame.minY,width:controlSize,height:controlSize)
        menu?.frame = view.bounds
        board.frame = CGRect(x:r.midX-220*k,y:top,width:440*k,height:Board.logicalHeight*k)
        resultOverlay.frame = view.bounds
        resultOverlay.boardFrame = board.frame
        background.frame = CGRect(x:board.frame.minX,y:top,width:440*k,height:800*k)
        wheel.bounds = CGRect(x:0,y:0,width:440*k,height:800*k)
        coinButton.frame = CGRect(x:board.frame.minX+278*k,y:top+2,width:86*k,height:44)
        wheel.layer.position = CGPoint(x:r.midX,y:board.frame.minY+272*k)
        surface.frame = CGRect(x:board.frame.minX+56*k,y:board.frame.minY+108*k,width:328*k,height:328*k)
    }
    func reset(_ quick:Bool,number:Int){
        if let previous = board.level, analyticsAttempt != nil {
            finishAttempt(previous, outcome:previous.won != nil ? "win" : previous.lost != nil ? "fail":"abandoned")
        }
        staged = false
        bonusClaimed = false
        heartTaken = false
        bonusAt = nil
        bonusCoins = 0
        coinsLanded = 0
        selectedPower = nil
        resultOverlay.isHidden = true
        resultOverlay.level = nil
        board.winCoins = 0
        board.rewardedWinAvailable = false
        board.rewardedRescueAvailable = false
        let mode = number==current && cleared<Campaign.count ? progress.integer(forKey:"tileMode"):0
        board.quick = quick
        board.level = Level(t,quick:quick,number:number,difficulty:mode)
        attemptDifficulty = g.pattern?.difficulty ?? 0
        view.setNeedsLayout()
        if g.illustrated {
            wheel.image = UIGraphicsImageRenderer(size:CGSize(width:440,height:800)).image { context in
                let c = context.cgContext
                c.setFillColor(UIColor(red:0.065,green:0.12,blue:0.24,alpha:1).cgColor)
                c.fillEllipse(in:CGRect(x:61,y:113,width:318,height:318))
            }
        } else {wheel.image = UIImage(named:g.colors.count==3 ? "Wheel3":"Wheel")}
        UserDefaults.standard.set(number,forKey:"playLevel")
        demoNext = 1
        UserDefaults.standard.set(!quick,forKey:"original")
        g.cue = { [weak self] event in
            guard let self else {return}
            switch event {case .pop,.win:self.popAt = self.g.time;default: break}
            if case .win = event, self.heartTaken {
                self.hearts.give()
                self.heartTaken = false
            }
            if !self.demo && self.g.number==self.cleared+1 {
                switch event {
                case .stage:self.staged = true
                case .lose:
                    self.progress.set(-1,forKey:"tileMode")
                    self.progress.set(0,forKey:"cleanRun")
                case .win:
                    let run = self.staged ? 0:min(1,max(0,self.progress.integer(forKey:"cleanRun")))+1
                    self.progress.set(run,forKey:"cleanRun")
                    self.progress.set(run>=2 ? 1:0,forKey:"tileMode")
                    self.board.winCoins = self.wallet.rewardFirstClear(level:self.g.number)
                    self.progress.set(self.g.number,forKey:"roadWins")
                default:break
                }
            }
            self.recordGameplay(event)
            self.feedback.handle(event)
        }
        drag = nil;turn = 0;popAt = -1;last = 0;acc = 0
    }
    func pause(_ active:Bool){
        link?.isPaused = active || paused;last = 0;drag = nil
        if active || paused {feedback.flow(0);feedback.pause()} else {feedback.resume()}
    }
    @objc func frame(_ link:CADisplayLink){
        guard surface.bounds.width>0 else {return}
        acc += last==0 ? 0 : min(0.1,link.timestamp-last);last = link.timestamp
        while acc>=1.0/60 {g.step();acc -= 1.0/60}
        if demo && g.time>=demoNext && !g.ended {
            demoNext = g.time+1
            if let slot = g.stage.firstIndex(where:{$0 != nil}) {g.send(slot)}
            else {g.send()}
        }
        if g.ended {
            board.rewardedRescueAvailable = g.canRescue && RewardedAds.shared.isReady(.rescue) && !rewardInProgress
            board.rewardedWinAvailable = g.won != nil && board.winCoins>0 && !bonusClaimed &&
                wallet.canRewardWinBonus(level:g.number) && RewardedAds.shared.isReady(.winBonus) && !rewardInProgress
        }
        feedback.flow(g.flights.count)
        updateHud()
        let dt = g.time-popAt
        let shake:CGFloat = UIAccessibility.isReduceMotionEnabled ? 0 : CGFloat(t.shake*(1-clamp(dt/t.shakeTime))*sin(135*dt))
        view.bounds.origin.x = shake
        wheel.transform = CGAffineTransform(rotationAngle:CGFloat(g.rotation))
        surface.draw()
        board.setNeedsDisplay()
        if g.ended {
            resultOverlay.level = g
            resultOverlay.winCoins = board.winCoins
            resultOverlay.rescueCost = wallet.rescueCost
            resultOverlay.canAffordRescue = board.canAffordRescue
            resultOverlay.rewardedRescueAvailable = board.rewardedRescueAvailable
            resultOverlay.rewardedWinAvailable = board.rewardedWinAvailable
            resultOverlay.bonusAt = bonusAt
            resultOverlay.bonusCoins = bonusCoins
            resultOverlay.balance = wallet.balance
            resultOverlay.hearts = hearts.count
            let landed = resultOverlay.landedCount(g)
            if landed>coinsLanded {feedback.coin();coinsLanded = landed}
            resultOverlay.isHidden = false
            resultOverlay.setNeedsDisplay()
        } else {
            resultOverlay.isHidden = true
        }
    }
    func draw(in view:MTKView) {
        renderer.draw(view,g)
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize) {}
    private func removeMenu(){
        menu?.removeFromSuperview()
        menu = nil
    }

    private func resumeGame(){
        removeMenu()
        paused = false
        pause(false)
        UIAccessibility.post(notification:.screenChanged,argument:pauseButton)
    }

    private func showMenu(_ page:GameMenu.Page){
        removeMenu()
        paused = true
        pause(true)
        view.bounds.origin.x = 0

        let panel = GameMenu(frame:view.bounds,page:page,level:g.number)
        switch page {
        case .pause:
            panel.addAction("Resume",icon:"play.fill",primary:true){[weak self] in self?.resumeGame()}
            let costs = heartTaken && !g.ended ? "  ·  −1 ♥" : ""
            panel.addAction("Home"+costs,icon:"map.fill"){[weak self] in self?.openJourney()}
            panel.addAction("Coin shop",icon:"coin"){[weak self] in self?.showCoinShop()}
            panel.addAction("Restart level"+costs,icon:"arrow.counterclockwise"){[weak self] in
                guard let self else {return}
                self.reset(self.board.quick,number:self.g.number)
                self.resumeGame()
            }
        case .hearts:
            let count = hearts.count
            if let next = hearts.nextIn {
                panel.addText("\(count) of \(Hearts.max) hearts. The next one comes back in \(Self.clock(next)).\nStarting a level uses a heart. Winning gives it back.")
                panel.addAction("Refill hearts  ·  \(Hearts.refillCost)",icon:"coin",primary:true){[weak self] in self?.refillHearts()}
                if RewardedAds.shared.isReady(.hearts) {
                    panel.addAction("Watch video  ·  +1 heart",icon:"play.rectangle.fill"){[weak self] in
                        self?.removeMenu()
                        self?.offerVideo(.hearts)
                    }
                }
                panel.addAction("Home",icon:"map.fill"){[weak self] in self?.openJourney()}
                panel.addAction("Close",icon:"xmark"){[weak self] in self?.resumeGame()}
            } else {
                panel.addText("Your hearts are full. Starting a level uses one, and winning gives it back.")
                panel.addAction("Resume",icon:"play.fill",primary:true){[weak self] in self?.resumeGame()}
            }
        case .analytics:
            panel.addText("Share optional gameplay and purchase metrics to help us improve Sand Tide. You can change your choice in Settings.")
            panel.addAction("Allow analytics",icon:"chart.bar.fill",primary:true){[weak self] in
                guard let self else {return}
                SandAnalytics.shared.setEnabled(true)
                SandAnalytics.shared.setProgress(self.cleared)
                if self.g.won != nil {self.advanceAfterResult()} else {self.resumeGame()}
            }
            panel.addAction("No thanks",icon:"xmark"){[weak self] in
                SandAnalytics.shared.setEnabled(false)
                guard let self else {return}
                if self.g.won != nil {self.advanceAfterResult()} else {self.resumeGame()}
            }
        case .settings:
            panel.addToggle("Sound",icon:"speaker.wave.2.fill",isOn:feedback.sound){[weak self] enabled in
                self?.feedback.sound = enabled
            }
            panel.addToggle("Haptics",icon:"waveform",isOn:feedback.touch){[weak self] enabled in
                self?.feedback.touch = enabled
            }
            #if LEVEL_JUMP
            panel.addAction("Jump to level (test)",icon:"forward.fill"){[weak self] in self?.askForLevel()}
            #endif
            if g.number==1 {
                panel.addAction(board.quick ? "Switch to web start" : "Switch to quick start",icon:"arrow.clockwise"){[weak self] in
                    guard let self else {return}
                    self.reset(!self.board.quick,number:1)
                    self.resumeGame()
                }
            }
            if SandAnalytics.shared.isConfigured {
                panel.addToggle("Gameplay analytics",icon:"chart.bar.fill",isOn:SandAnalytics.shared.isEnabled){[weak self] enabled in
                    SandAnalytics.shared.setEnabled(enabled)
                    if !enabled {self?.analyticsAttempt = nil}
                    else if let self {SandAnalytics.shared.setProgress(self.cleared)}
                }
            }
            if AdMobProvider.shared.requiresPrivacyOptions {
                panel.addAction("Ad privacy choices",icon:"hand.raised.fill"){[weak self] in
                    guard let self else {return}
                    Task { @MainActor in
                        await AdMobProvider.shared.presentPrivacyOptions(from:self)
                    }
                }
            }
            panel.addAction("Resume",icon:"play.fill",primary:true){[weak self] in self?.resumeGame()}
        }
        menu = panel
        view.addSubview(panel)
        UIAccessibility.post(notification:.screenChanged,argument:panel.heading)
    }
    #if LEVEL_JUMP
    /// Only in builds that pass LEVEL_JUMP. Progress and rewards need the next
    /// uncleared level, so a jump ahead earns neither. Paid rescues still spend coins.
    private func askForLevel(){
        let alert = UIAlertController(title:"Jump to level",message:"1–\(Campaign.count). Levels ending in 5 or 8 are hard, 0 is a finale.",preferredStyle:.alert)
        alert.addTextField { $0.keyboardType = .numberPad;$0.placeholder = "225" }
        alert.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        alert.addAction(UIAlertAction(title:"Play",style:.default){ [weak self,weak alert] _ in
            guard let self, let n = Int(alert?.textFields?.first?.text ?? ""), (1...Campaign.count).contains(n) else {return}
            self.reset(self.board.quick,number:n)
            self.resumeGame()
        })
        present(alert,animated:true)
    }
    #endif
    @objc private func walletChanged(){
        board.coinBalance = wallet.balance
        board.rescueCost = wallet.rescueCost
        coinButton.accessibilityValue = "\(wallet.balance) coins"
        board.setNeedsDisplay()
    }

    private func showCoinShop(){
        guard presentedViewController==nil, !rewardInProgress else {return}
        let wasPaused = paused
        paused = true
        pause(true)
        let shop = CoinShopController(wallet:wallet)
        shop.source = g.lost != nil ? "rescue":"gameplay"
        shop.modalPresentationStyle = .fullScreen
        shop.onClose = { [weak self] in
            guard let self else {return}
            self.paused = wasPaused
            self.walletChanged()
            self.pause(false)
        }
        present(shop,animated:true)
    }

    private func continueForCoins(){
        guard g.canRescue, !rewardInProgress else {return}
        guard wallet.balance >= wallet.rescueCost else {showCoinShop();return}
        let level = g
        paused = true
        rewardInProgress = true
        pause(true)
        Task { @MainActor in
            let paid = await wallet.spendForRescue()
            if paid {
                if g === level && level.rescue() {recordRescue("coins")}
                else {wallet.refundRescue()}
            }
            rewardInProgress = false
            paused = false
            pause(false)
            board.setNeedsDisplay()
            if !paid {showCoinShop()}
        }
    }

    private func offerVideo(_ placement:RewardedAds.Placement){
        guard !rewardInProgress, RewardedAds.shared.isReady(placement) else {return}
        let level = g
        paused = true
        rewardInProgress = true
        pause(true)
        Task { @MainActor [weak self] in
            guard let self else {return}
            let completed = await RewardedAds.shared.show(placement,from:self)
            self.rewardInProgress = false
            if completed && self.g === level {
                switch placement {
                case .rescue:
                    if level.rescue() {self.recordRescue("rewarded_ad")}
                case .winBonus:
                    let bonus = self.wallet.rewardWinBonus(level:level.number)
                    self.bonusClaimed = bonus>0
                    if bonus>0 {self.bonusCoins = bonus;self.bonusAt = level.time}
                case .hearts:
                    self.hearts.give()
                case .shopCoins:
                    break
                }
            }
            self.paused = false
            self.pause(false)
            self.board.setNeedsDisplay()
        }
    }

    private func advanceAfterResult(){
        removeMenu()
        paused = false
        let next = g.won != nil && g.number<Campaign.count ? g.number+1:g.number
        reset(board.quick,number:next)
        pause(false)
    }

    private func beginAttemptIfNeeded(){
        #if LEVEL_JUMP
        return // Keep test play out of the difficulty metrics.
        #else
        guard analyticsAttempt==nil, !demo, !g.ended, SandAnalytics.shared.isEnabled else {return}
        let attempt = LevelAttempt(level:g.number,attempt:SandAnalytics.shared.nextAttempt(level:g.number),
                                   difficulty:attemptDifficulty,beganAt:g.time)
        analyticsAttempt = attempt
        SandAnalytics.shared.log("level_start",attempt.base)
        #endif
    }

    private func recordSend(fromStaging:Bool){
        beginAttemptIfNeeded()
        if fromStaging {analyticsAttempt?.stagingReplays += 1}
        else {analyticsAttempt?.deliveries += 1}
    }

    private func recordGameplay(_ event:Cue){
        guard analyticsAttempt != nil else {return}
        switch event {
        case .stage:
            let occupied = g.stage.compactMap{$0}.count
            let priorPeak = analyticsAttempt?.peakStaging ?? 0
            analyticsAttempt?.peakStaging = max(priorPeak,occupied)
        case .lose:
            analyticsAttempt?.overflowCount += 1
            if let attempt = analyticsAttempt {
                SandAnalytics.shared.log("level_overflow",attempt.metrics(g))
            }
            if !g.canRescue {finishAttempt(g,outcome:"fail")}
        case .win:
            finishAttempt(g,outcome:"win")
            SandAnalytics.shared.setProgress(cleared)
        default:break
        }
    }

    private func recordRescue(_ source:String){
        analyticsAttempt?.rescueCount += 1
        let occupied = g.stage.compactMap{$0}.count
        let priorPeak = analyticsAttempt?.peakStaging ?? 0
        analyticsAttempt?.peakStaging = max(priorPeak,occupied)
        SandAnalytics.shared.log("level_rescue",[
            "level_number":g.number,"source":source,"staging_capacity":g.stage.count
        ])
    }

    private func finishAttempt(_ game:Level,outcome:String){
        guard let attempt = analyticsAttempt else {return}
        analyticsAttempt = nil
        let details:[String:Any] = ["success":outcome=="win" ? 1:0,"outcome":outcome]
        SandAnalytics.shared.log("level_end",attempt.metrics(game).merging(details){_,new in new})
    }

    func location(_ touches:Set<UITouch>)->V? {
        guard board.bounds.width>0, let p = touches.first?.location(in:board) else {return nil}
        return V(Float(p.x),Float(p.y))*Float(440/board.bounds.width)
    }
    override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent?){
        guard !paused, let p = location(touches) else {return}
        let d = p-hub
        if !g.ended && SandAnalytics.shared.shouldAsk &&
            (hypot(d.x,d.y)<164 || abs(p.y-Level.dock(1).y)<42 || abs(p.y-572)<47) {
            showMenu(.analytics)
            return
        }
        if abs(p.y-44)<16 && abs(p.x-321)<44 {showMenu(.hearts);return}
        if abs(p.y-Board.powerCenter(0).y)<32 {
            for power in Power.allCases where abs(p.x-Board.powerCenter(power.rawValue).x)<46 {tapPower(power)}
            return
        }
        if hypot(d.x,d.y)<164 {
            if selectedPower == .giant {board.warn("Tap an elephant below")}
            beginAttemptIfNeeded();drag = atan2(d.y,d.x);return
        }
        let giant = selectedPower == .giant
        if selectedPower != nil && !giant {selectedPower = nil}
        if abs(p.y-Level.dock(1).y)<42 {
            for i in g.delivered.indices where abs(p.x-Level.dock(i).x)<51 {
                // An elephant cannot be tapped while it is still moving up.
                guard g.delivered[i] != nil, g.arrival(i)>=1 else {continue}
                if giant {useGiant(dock:i);continue}
                guard g.available>0 else {board.warn("No free tray. Wait for one to return");continue}
                guard takeHeart() else {return}
                if g.send(dock:i) {recordSend(fromStaging:false)}
            }
        }
        if abs(p.y-572)<47, let slot = g.stage.indices.min(by:{
            abs(g.stagePosition($0).x-p.x)<abs(g.stagePosition($1).x-p.x)
        }), abs(g.stagePosition(slot).x-p.x)<Level.stageSpacing(g.stage.count)/2, let parked = g.stage[slot],
           parked.age>=g.t.returnTime {
            if giant {useGiant(slot:slot);return}
            guard g.available>0 else {board.warn("No free tray. Wait for one to return");return}
            guard takeHeart() else {return}
            if g.send(slot) {recordSend(fromStaging:true)}
        }
    }

    /// Starting a level costs a heart, unless it is a tutorial level or already paid.
    private func takeHeart()->Bool {
        if heartTaken || g.number<=Hearts.freeThrough || demo {return true}
        if hearts.take() {heartTaken = true;return true}
        showMenu(.hearts)
        return false
    }

    static func clock(_ seconds:TimeInterval)->String {
        let s = Int(seconds.rounded(.up))
        return String(format:"%d:%02d",s/60,s%60)
    }

    private func updateHud(){
        let count = hearts.count
        board.hearts = count
        board.heartTimer = hearts.nextIn.map{Self.clock($0)}
        board.coinBalance = wallet.balance-(g.won != nil ? resultOverlay.unlanded(g):0)
        if let picked = selectedPower, picked != .giant, g.time-selectedAt>3 {selectedPower = nil}
        if g.ended {selectedPower = nil}
        let used = [g.extraTray,g.extraSpace,g.giantUsed]
        board.powers = Power.allCases.map { power in
            Board.PowerSlot(unlocked:power.unlocked(at:g.number),used:used[power.rawValue],
                            free:Power.isFree(power),selected:selectedPower==power,
                            cost:power.cost,unlockLevel:power.unlockLevel)
        }
    }

    private func tapPower(_ power:Power){
        guard g.illustrated, !g.ended, !powerInProgress else {return}
        guard power.unlocked(at:g.number) else {board.warn("\(power.title) unlocks at level \(power.unlockLevel)");return}
        let used = [g.extraTray,g.extraSpace,g.giantUsed][power.rawValue]
        guard !used else {board.warn("\(power.title) already used this level");return}
        let free = Power.isFree(power)
        guard free || wallet.balance>=power.cost else {showCoinShop();return}
        if power == .giant {
            selectedPower = selectedPower == .giant ? nil:.giant
            return
        }
        // A paid power takes a second tap, so a stray touch never spends coins.
        if free || (selectedPower == power && g.time-selectedAt<=3) {
            selectedPower = nil
            buy(power){ power == .tray ? $0.addTray() : $0.addSpace() }
        } else {
            selectedPower = power
            selectedAt = g.time
        }
    }

    private func useGiant(dock:Int? = nil,slot:Int? = nil){
        let ok = dock.map{g.giantTarget(dock:$0)} ?? slot.map{g.giantTarget(slot:$0)} ?? false
        guard ok else {board.warn("The giant needs an awake elephant");return}
        selectedPower = nil
        buy(.giant){ $0.giant(dock:dock,slot:slot) }
    }

    /// Pays for a power, or uses the free first one, then applies it to this run.
    private func buy(_ power:Power,apply:@escaping (Level)->Bool){
        guard takeHeart() else {return}
        beginAttemptIfNeeded()
        let level = g
        if Power.isFree(power) {
            if apply(level) {Power.useFree(power);recordPower(power,paid:false)}
            return
        }
        powerInProgress = true
        Task { @MainActor in
            let paid = await wallet.spend(power.cost,source:"power_\(power)")
            powerInProgress = false
            guard paid else {showCoinShop();return}
            if g === level && apply(level) {recordPower(power,paid:true)}
            else {wallet.refund(power.cost,source:"power_\(power)")}
        }
    }

    private func recordPower(_ power:Power,paid:Bool){
        SandAnalytics.shared.log("power_used",["level_number":g.number,"power":"\(power)","paid":paid ? 1:0])
    }

    private func refillHearts(){
        guard wallet.balance>=Hearts.refillCost else {showCoinShop();return}
        Task { @MainActor in
            if await wallet.spend(Hearts.refillCost,source:"hearts") {
                hearts.fill()
                resumeGame()
            } else {showCoinShop()}
        }
    }
    private func handleResultTap(_ p:V) {
        guard !paused, let action = resultOverlay.action(at:p,g) else {return}
        switch action {
        case .rescueCoins: continueForCoins()
        case .rescueVideo: offerVideo(.rescue)
        case .bonusVideo: offerVideo(.winBonus)
        case .next:
            if g.won != nil && SandAnalytics.shared.shouldAsk {showMenu(.analytics)}
            else {advanceAfterResult()}
        }
    }
    override func touchesMoved(_ touches:Set<UITouch>,with event:UIEvent?){
        guard let old = drag, let p = location(touches) else {return}
        let d = p-hub
        guard hypot(d.x,d.y)>19 else {return}
        let a = atan2(d.y,d.x), delta = wrapped(a-old)
        g.rotation = wrapped(g.rotation+delta);drag = a;turn += abs(delta)
        if turn>=t.rotateDegrees*tau/360 {turn = 0;feedback.handle(.rotate)}
    }
    override func touchesEnded(_ touches:Set<UITouch>,with event:UIEvent?){drag = nil}
    override func touchesCancelled(_ touches:Set<UITouch>,with event:UIEvent?){drag = nil}
}
