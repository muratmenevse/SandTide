import StoreKit
import UIKit

/// A game-styled store. Prices are always supplied by StoreKit, never hardcoded.
@MainActor
final class CoinShopController:UIViewController {
    var onClose:(() -> Void)?
    var source = "unknown"
    private let wallet:CoinWallet
    private let sky = StarBackground()
    private let scroll = UIScrollView()
    private let content = UIStackView()
    private let balance = UILabel()
    private let status = UILabel()
    private let offers = UIStackView()
    private let reward = UIButton(type:.custom)
    private var productsByID = [String:Product]()
    private var packButtons = [String:UIButton]()
    private var packBadges = [String:UILabel]()
    private var packDetails = [String:UILabel]()
    private var busy = false

    private let gold = UIColor(red:1,green:0.79,blue:0.35,alpha:1)
    private let mint = UIColor(red:0.43,green:0.96,blue:0.83,alpha:1)
    private let steel = UIColor(red:0.67,green:0.79,blue:0.94,alpha:1)
    private let ink = UIColor(red:0.06,green:0.12,blue:0.24,alpha:1)
    private let panel = UIColor(red:0.12,green:0.22,blue:0.40,alpha:1)

    convenience init() {self.init(wallet:.shared)}

    init(wallet:CoinWallet) {
        self.wallet = wallet
        super.init(nibName:nil,bundle:nil)
        modalPresentationStyle = .fullScreen
    }
    required init?(coder:NSCoder) {fatalError("Use init(wallet:)")}
    override var prefersStatusBarHidden:Bool {true}

    override func viewDidLoad() {
        super.viewDidLoad()
        SandAnalytics.shared.log("coin_shop_view",["source":source,"coin_balance":wallet.balance])
        view.backgroundColor = ink
        sky.contentMode = .redraw
        sky.isUserInteractionEnabled = false
        let close = GameMenuButton(symbol:"xmark",label:"Close coin shop")
        close.addAction(UIAction { [weak self] _ in
            guard let self else {return}
            let callback = self.onClose
            self.dismiss(animated:true,completion:callback)
        },for:.touchUpInside)
        let heading = label(LedgerStore.localTest ? "Test coin shop" : "Coin shop",size:30,weight:.heavy,color:.white)
        let top = UIStackView(arrangedSubviews:[heading,close])
        top.alignment = .center
        top.spacing = 12
        close.widthAnchor.constraint(equalToConstant:48).isActive = true
        close.heightAnchor.constraint(equalToConstant:48).isActive = true
        for item in [sky,top,scroll] {
            view.addSubview(item)
            item.translatesAutoresizingMaskIntoConstraints = false
        }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            sky.topAnchor.constraint(equalTo:view.topAnchor),
            sky.bottomAnchor.constraint(equalTo:view.bottomAnchor),
            sky.leadingAnchor.constraint(equalTo:view.leadingAnchor),
            sky.trailingAnchor.constraint(equalTo:view.trailingAnchor),
            top.topAnchor.constraint(equalTo:safe.topAnchor,constant:6),
            top.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:22),
            top.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-22),
            scroll.topAnchor.constraint(equalTo:top.bottomAnchor,constant:12),
            scroll.bottomAnchor.constraint(equalTo:safe.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo:safe.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo:safe.trailingAnchor)
        ])
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.addSubview(content)
        content.translatesAutoresizingMaskIntoConstraints = false
        content.axis = .vertical
        content.spacing = 14
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo:scroll.contentLayoutGuide.topAnchor,constant:4),
            content.bottomAnchor.constraint(equalTo:scroll.contentLayoutGuide.bottomAnchor,constant:-24),
            content.leadingAnchor.constraint(equalTo:scroll.contentLayoutGuide.leadingAnchor,constant:22),
            content.trailingAnchor.constraint(equalTo:scroll.contentLayoutGuide.trailingAnchor,constant:-22),
            content.widthAnchor.constraint(equalTo:scroll.frameLayoutGuide.widthAnchor,constant:-44)
        ])
        balance.font = .monospacedDigitSystemFont(ofSize:36,weight:.heavy)
        balance.textColor = gold
        balance.textAlignment = .center
        let intro = label("Your balance",size:15,weight:.semibold,color:steel)
        intro.textAlignment = .center
        let rescue = label("\(wallet.rescueCost) coins  ·  Rescue a run",size:13,weight:.bold,color:mint)
        rescue.textAlignment = .center
        addCard([intro,balance,rescue],padding:18)

        content.addArrangedSubview(label("Coin packs",size:19,weight:.bold,color:.white))
        offers.axis = .vertical
        offers.spacing = 10
        content.addArrangedSubview(offers)
        for pack in CoinWallet.Pack.all {addPack(pack)}

        content.addArrangedSubview(label("Earn free coins",size:19,weight:.bold,color:.white))
        let tips = label("Clear new levels to earn 20 coins, 40 on hard levels and 75 at the end of a chapter. Collect a daily gift on the journey map.",size:14,weight:.medium,color:steel)
        addCard([tips,reward],padding:15)
        reward.heightAnchor.constraint(greaterThanOrEqualToConstant:44).isActive = true
        style(reward,title:"Watch ad  ·  +\(wallet.rewardedShopCoins)",enabled:false)
        reward.addAction(UIAction { [weak self] _ in
            Task { await self?.showRewardedAd() }
        },for:.touchUpInside)

        status.font = .systemFont(ofSize:13,weight:.medium)
        status.textColor = steel
        status.numberOfLines = 0
        status.textAlignment = .center
        content.addArrangedSubview(status)
        status.text = "Loading App Store offers…"

        NotificationCenter.default.addObserver(self,selector:#selector(refreshWallet),name:CoinWallet.didChange,object:wallet)
        NotificationCenter.default.addObserver(self,selector:#selector(adAvailabilityChanged),name:RewardedAds.didChange,object:nil)
        refreshWallet()
        refreshButtons()
        Task { [weak self] in await self?.loadProducts() }
    }

    deinit {NotificationCenter.default.removeObserver(self)}

    private func label(_ text:String,size:CGFloat,weight:UIFont.Weight,color:UIColor)->UILabel {
        let view = UILabel()
        view.text = text
        view.textColor = color
        view.font = .systemFont(ofSize:size,weight:weight)
        view.numberOfLines = 0
        return view
    }

    private func addCard(_ children:[UIView],padding:CGFloat) {
        let card = UIStackView(arrangedSubviews:children)
        card.axis = .vertical
        card.spacing = 9
        card.isLayoutMarginsRelativeArrangement = true
        card.layoutMargins = UIEdgeInsets(top:padding,left:padding,bottom:padding,right:padding)
        card.backgroundColor = panel
        card.layer.cornerRadius = 19
        card.layer.borderColor = steel.withAlphaComponent(0.26).cgColor
        card.layer.borderWidth = 1
        content.addArrangedSubview(card)
    }

    private func addPack(_ pack:CoinWallet.Pack) {
        let tier = CoinWallet.Pack.all.firstIndex(where:{$0.id==pack.id}) ?? 0
        let badge = label(tier==0 ? "STARTER" : tier==1 ? "RECOMMENDED" : "BIGGEST PACK",
                          size:11,weight:.heavy,color:tier==1 ? mint:gold)
        badge.adjustsFontSizeToFitWidth = true
        badge.minimumScaleFactor = 0.72
        packBadges[pack.id] = badge

        let amount = label("\(pack.coins.formatted()) coins",size:21,weight:.heavy,color:.white)
        amount.adjustsFontSizeToFitWidth = true
        amount.minimumScaleFactor = 0.74
        let detail = label("Up to \(pack.coins/wallet.rescueCost) rescues",size:12,weight:.medium,color:steel)
        detail.adjustsFontSizeToFitWidth = true
        detail.minimumScaleFactor = 0.72
        packDetails[pack.id] = detail
        let copy = UIStackView(arrangedSubviews:[badge,amount,detail])
        copy.axis = .vertical
        copy.spacing = 3

        let icon = CoinPile(tier:tier)
        icon.widthAnchor.constraint(equalToConstant:66).isActive = true
        icon.heightAnchor.constraint(equalToConstant:70).isActive = true
        let button = UIButton(type:.custom)
        packButtons[pack.id] = button
        style(button,title:"Loading…",enabled:false)
        button.widthAnchor.constraint(greaterThanOrEqualToConstant:90).isActive = true
        button.heightAnchor.constraint(greaterThanOrEqualToConstant:44).isActive = true
        button.setContentHuggingPriority(.required,for:.horizontal)
        button.setContentCompressionResistancePriority(.required,for:.horizontal)
        button.accessibilityLabel = "Buy \(pack.coins.formatted()) coins"
        button.addAction(UIAction { [weak self] _ in
            Task { await self?.purchase(pack.id) }
        },for:.touchUpInside)
        let row = UIStackView(arrangedSubviews:[icon,copy,button])
        row.alignment = .center
        row.spacing = 8
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top:10,left:10,bottom:10,right:10)
        if tier==1 {
            row.backgroundColor = UIColor(red:0.11,green:0.31,blue:0.40,alpha:1)
        } else if tier==2 {
            row.backgroundColor = UIColor(red:0.23,green:0.24,blue:0.40,alpha:1)
        } else {
            row.backgroundColor = panel
        }
        row.layer.cornerRadius = 19
        row.layer.borderWidth = tier==0 ? 1:1.5
        row.layer.borderColor = (tier==0 ? steel.withAlphaComponent(0.22) : tier==1 ? mint:gold.withAlphaComponent(0.66)).cgColor
        offers.addArrangedSubview(row)
    }

    private func style(_ button:UIButton,title:String,enabled:Bool) {
        // Define both control states directly. Configuration.plain() automatically
        // dims disabled text, which makes the unavailable state hard to read on ink.
        button.configuration = nil
        button.setAttributedTitle(NSAttributedString(string:title,attributes:[
            .font:UIFont.systemFont(ofSize:14,weight:.heavy),
            .foregroundColor:ink
        ]),for:.normal)
        button.setAttributedTitle(NSAttributedString(string:title,attributes:[
            .font:UIFont.systemFont(ofSize:14,weight:.heavy),
            .foregroundColor:steel
        ]),for:.disabled)
        button.tintAdjustmentMode = .normal
        button.isEnabled = enabled
        button.backgroundColor = enabled ? gold:ink
        button.layer.cornerRadius = 12
    }

    private var productsLoaded = false
    private func refreshButtons() {
        let packs = CoinWallet.Pack.all
        // Compare the real storefront price per coin. The intended largest-pack
        // value is only advertised once it is supported by the localized prices.
        let rates = packs.compactMap { pack -> (id:String, rate:Decimal)? in
            guard let product = productsByID[pack.id],product.price>0 else {return nil}
            return (pack.id,product.price/Decimal(pack.coins))
        }
        let best = rates.count>1 ? rates.min(by:{$0.rate<$1.rate}):nil
        let reference = rates.first(where:{$0.id==packs.first?.id})?.rate
        let uniqueBest = best.flatMap { candidate in
            rates.filter{$0.rate==candidate.rate}.count==1 ? candidate.id:nil
        }

        for (index,pack) in packs.enumerated() {
            guard let button = packButtons[pack.id] else {continue}
            let product = productsByID[pack.id]
            style(button,title:product?.displayPrice ?? (productsLoaded ? "Unavailable":"Loading…"),
                  enabled:wallet.available && product != nil && !busy)
            let isBest = pack.id==uniqueBest
            packBadges[pack.id]?.text = isBest ? "BEST VALUE" :
                index==0 ? "STARTER" : index==1 ? "RECOMMENDED":"BIGGEST PACK"
            if let reference, let rate = rates.first(where:{$0.id==pack.id})?.rate,rate<reference {
                let saving = Int(NSDecimalNumber(decimal:(1-rate/reference)*100).doubleValue.rounded(.down))
                if saving>0 {
                    packDetails[pack.id]?.text = "Save \(saving)% per coin"
                    packDetails[pack.id]?.textColor = mint
                }
            }
        }
        let ready = wallet.available && RewardedAds.shared.isReady(.shopCoins)
        style(reward,title:ready ? "Watch ad  ·  +\(wallet.rewardedShopCoins)" : "No ads available",
              enabled:ready && !busy)
    }

    @objc private func adAvailabilityChanged() {refreshButtons()}

    @objc private func refreshWallet() {balance.text = wallet.balance.formatted()}

    private func loadProducts() async {
        guard wallet.available else {
            status.text = "Wallet unavailable. Restart the app to try again."
            return
        }
        do {
            try await wallet.refresh()
            refreshWallet()
            let products = try await wallet.products()
            productsByID = Dictionary(uniqueKeysWithValues:products.map{($0.id,$0)})
            status.text = products.isEmpty ? "App Store offers are unavailable in this build." : "Coin purchases are optional."
        } catch {
            status.text = "Could not sync purchases. Check your connection and reopen the shop."
        }
        productsLoaded = true
        refreshButtons()
    }

    private func purchase(_ id:String) async {
        guard !busy, let product = productsByID[id] else {return}
        SandAnalytics.shared.log("coin_pack_select",["product_id":id,"source":source])
        busy = true
        refreshButtons()
        let result = await wallet.purchase(product)
        SandAnalytics.shared.log("coin_pack_result",["product_id":id,"result":String(describing:result)])
        switch result {
        case .delivered: status.text = "Coins added to your balance."
        case .cancelled: status.text = "Purchase cancelled."
        case .pending: status.text = "Purchase pending. Coins will be added after approval."
        case .unavailable: status.text = "This coin pack is unavailable."
        case .failed: status.text = "Could not deliver coins. Restart the app to retry pending purchases."
        }
        busy = false
        refreshButtons()
    }

    private func showRewardedAd() async {
        guard !busy, RewardedAds.shared.isReady(.shopCoins) else {return}
        busy = true
        refreshButtons()
        let completed = await RewardedAds.shared.show(.shopCoins,from:self)
        if completed {
            status.text = wallet.rewardShopAd() ? "+\(wallet.rewardedShopCoins) coins" : "Could not save the reward."
        } else {
            status.text = "No reward earned. You can try again when an ad is available."
        }
        busy = false
        refreshButtons()
    }
}

// Coin art uses the same gold as the game HUD. Larger offers show increasingly
// substantial stacks while preserving a consistent card grid.
private final class CoinPile:UIView {
    let tier:Int
    init(tier:Int) {
        self.tier = tier
        super.init(frame:.zero)
        isOpaque = false
        isAccessibilityElement = false
        contentMode = .redraw
    }
    required init?(coder:NSCoder){fatalError("Use init(tier:)")}

    override func draw(_ rect:CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else {return}
        c.saveGState()
        c.scaleBy(x:bounds.width/66,y:bounds.height/70)
        UIColor.black.withAlphaComponent(0.20).setFill()
        c.fillEllipse(in:CGRect(x:3,y:58,width:60,height:9))

        func coin(x:CGFloat,y:CGFloat,w:CGFloat,face:Bool){
            let top = CGRect(x:x,y:y,width:w,height:w*0.58)
            let rim = top.offsetBy(dx:0,dy:3)
            UIColor(red:0.60,green:0.33,blue:0.05,alpha:1).setFill()
            c.fillEllipse(in:rim)
            UIColor(red:0.95,green:0.56,blue:0.09,alpha:1).setFill()
            c.fillEllipse(in:top.offsetBy(dx:0,dy:1.8))
            UIColor(red:1,green:0.81,blue:0.31,alpha:1).setFill()
            c.fillEllipse(in:top)
            UIColor(red:1,green:0.94,blue:0.61,alpha:1).setStroke()
            c.setLineWidth(1.2)
            c.strokeEllipse(in:top.insetBy(dx:1.6,dy:1.4))
            if face {
                UIColor(red:0.81,green:0.46,blue:0.06,alpha:1).setStroke()
                c.setLineWidth(1)
                c.strokeEllipse(in:top.insetBy(dx:3.8,dy:3))
                let star = UIBezierPath()
                let center = CGPoint(x:top.midX,y:top.midY)
                for i in 0..<8 {
                    let a = CGFloat(i) * .pi / 4 - .pi / 2
                    let r:CGFloat = i.isMultiple(of:2) ? w*0.16:w*0.07
                    let p = CGPoint(x:center.x+cos(a)*r,y:center.y+sin(a)*r*0.70)
                    if i==0 {star.move(to:p)} else {star.addLine(to:p)}
                }
                star.close()
                UIColor(red:0.82,green:0.45,blue:0.05,alpha:1).setFill()
                star.fill()
            }
        }

        func stack(_ x:CGFloat,_ base:CGFloat,_ w:CGFloat,_ count:Int){
            for i in 0..<count {
                coin(x:x,y:base-CGFloat(i)*4.1-w*0.58,w:w,face:i==count-1)
            }
        }

        switch tier {
        case 0:
            stack(18,58,30,3)
            coin(x:34,y:53,w:22,face:true)
        case 1:
            stack(8,54,30,6)
            stack(32,59,29,4)
            coin(x:4,y:54,w:25,face:true)
        default:
            stack(22,53,35,9)
            stack(0,59,29,5)
            stack(37,60,28,6)
            coin(x:22,y:55,w:28,face:true)
        }
        c.restoreGState()
    }
}
