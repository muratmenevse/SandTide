import UIKit

final class JourneyController:UIViewController {
    var cleared = 0
    var playing:Int?
    var choose:((Int?)->Void)?
    private let scroll = UIScrollView()
    private let sky = StarBackground()
    private let titleView = UILabel()
    private let progress = UILabel()
    private let action = UIButton(type:.system)
    private let close = UIButton(type:.system)
    private let coins = UIButton(type:.custom)
    private let wallet = CoinWallet.shared
    private let gift = UIButton(type:.system)
    private let routes = CALayer()
    private let progressBar = UIProgressView(progressViewStyle:.default)
    private let accent = UIColor(red:0.64,green:0.86,blue:1,alpha:1)
    private let chapterColors: [UIColor] = [
        UIColor(red:0.17,green:0.84,blue:0.94,alpha:1),
        UIColor(red:1,green:0.58,blue:0.37,alpha:1),
        UIColor(red:0.72,green:0.56,blue:1,alpha:1),
        UIColor(red:0.39,green:0.96,blue:0.74,alpha:1),
        UIColor(red:1,green:0.77,blue:0.40,alpha:1)
    ]
    private let ink = UIColor(red:0.05,green:0.1,blue:0.22,alpha:1)
    private var nextLevel:Int {min(Campaign.count,cleared+1)}
    private var previousSize = CGSize.zero
    override var prefersStatusBarHidden:Bool {true}

    override func viewDidLoad(){
        super.viewDidLoad()
        for item in [sky,scroll,titleView,progress,progressBar,action,gift,close,coins] as [UIView] {view.addSubview(item)}
        scroll.layer.addSublayer(routes)
        sky.contentMode = .redraw
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        titleView.text = cleared==Campaign.count ? "Journey complete!" : "Sand Tide"
        titleView.textColor = .white
        titleView.font = .systemFont(ofSize:26,weight:.heavy)
        progress.textColor = accent
        progress.font = .boldSystemFont(ofSize:15)
        progress.text = "\(cleared) of \(Campaign.count) cleared  ·  "+Campaign.chapters[(nextLevel-1)/10]
        progressBar.progress = Float(cleared)/Float(Campaign.count)
        progressBar.progressTintColor = accent
        progressBar.trackTintColor = .white.withAlphaComponent(0.15)
        close.isHidden = playing==nil
        gift.layer.cornerRadius = 22
        gift.layer.borderWidth = 1.5
        gift.layer.borderColor = UIColor.systemYellow.withAlphaComponent(0.7).cgColor
        gift.backgroundColor = ink
        gift.tintColor = .systemYellow
        gift.titleLabel?.font = .systemFont(ofSize:15,weight:.bold)
        gift.setImage(UIImage(systemName:"gift.fill"),for:.normal)
        gift.addAction(UIAction { [weak self] _ in
            guard let self else {return}
            let amount = self.wallet.claimDailyGift()
            if amount>0 {UIAccessibility.post(notification:.announcement,argument:"\(amount) coins collected")}
            self.refreshGift()
        },for:.touchUpInside)
        refreshGift()
        var coinStyle = UIButton.Configuration.plain()
        coinStyle.image = Coin.image(18)
        coinStyle.imagePadding = 5
        coinStyle.contentInsets = NSDirectionalEdgeInsets(top:5,leading:8,bottom:5,trailing:8)
        coinStyle.baseForegroundColor = .systemYellow
        coinStyle.titleTextAttributesTransformer = .init { original in
            var attributes = original
            attributes.font = .monospacedDigitSystemFont(ofSize:14,weight:.bold)
            return attributes
        }
        coins.configuration = coinStyle
        coins.backgroundColor = ink
        coins.layer.cornerRadius = 15
        coins.layer.borderWidth = 1
        coins.layer.borderColor = UIColor.systemYellow.withAlphaComponent(0.5).cgColor
        coins.accessibilityLabel = "Coins and shop"
        coins.addAction(UIAction { [weak self] _ in self?.openCoinShop() },for:.touchUpInside)
        NotificationCenter.default.addObserver(self,selector:#selector(refreshCoins),name:CoinWallet.didChange,object:nil)
        refreshCoins()
        close.setImage(UIImage(systemName:"xmark.circle.fill"),for:.normal)
        close.tintColor = .white
        close.addAction(UIAction { [weak self] _ in self?.finish(nil) },for:.touchUpInside)
        action.layer.cornerRadius = 25
        action.backgroundColor = .systemYellow
        action.setTitleColor(ink,for:.normal)
        action.titleLabel?.font = .systemFont(ofSize:18,weight:.heavy)
        let verb = cleared==Campaign.count ? "Replay" : playing==nextLevel ? "Resume":"Play"
        action.setTitle("\(verb)  ·  \(nextLevel)  \(Level.title(nextLevel))",for:.normal)
        action.addAction(UIAction { [weak self] _ in
            guard let self else {return}
            self.finish(self.playing==self.nextLevel ? nil:self.nextLevel)
        },for:.touchUpInside)
    }
    private func refreshGift(){
        let next = wallet.dailyGift
        gift.isHidden = next==nil
        if let next {
            let title = "  Day \(next.step+1) gift  ·  🪙 +\(next.coins)"
            gift.setAttributedTitle(Coin.text(title,font:.systemFont(ofSize:15,weight:.bold),color:.systemYellow),for:.normal)
            gift.accessibilityLabel = Coin.spoken(title)
        }
        view.setNeedsLayout()
    }
    @objc private func refreshCoins(){
        coins.configuration?.title = wallet.balance.formatted()
        coins.accessibilityValue = "\(wallet.balance) coins"
    }

    private func openCoinShop(){
        guard presentedViewController==nil else {return}
        let shop = CoinShopController(wallet:wallet)
        shop.source = "journey"
        shop.modalPresentationStyle = .fullScreen
        shop.onClose = { [weak self] in self?.refreshCoins() }
        present(shop,animated:true)
    }
    private func finish(_ number:Int?){
        let callback = choose
        choose = nil
        dismiss(animated:!UIAccessibility.isReduceMotionEnabled){callback?(number)}
    }
    override func viewDidLayoutSubviews(){
        super.viewDidLayoutSubviews()
        let r = view.safeAreaLayoutGuide.layoutFrame
        sky.frame = view.bounds
        let trailing = playing==nil ? CGFloat(16):CGFloat(62)
        coins.frame = CGRect(x:r.maxX-trailing-92,y:r.minY+9,width:92,height:35)
        titleView.frame = CGRect(x:r.minX+22,y:r.minY+6,width:max(80,r.width-trailing-124),height:36)
        titleView.adjustsFontSizeToFitWidth = true
        titleView.minimumScaleFactor = 0.67
        progress.frame = CGRect(x:r.minX+22,y:r.minY+42,width:r.width-24,height:24)
        close.frame = CGRect(x:r.maxX-56,y:r.minY+8,width:48,height:48)
        progressBar.frame = CGRect(x:r.minX+22,y:r.minY+72,width:r.width-44,height:4)
        let width = min(340,r.width-36)
        action.frame = CGRect(x:r.midX-width/2,y:r.maxY-60,width:width,height:50)
        gift.frame = CGRect(x:action.frame.minX,y:action.frame.minY-52,width:width,height:44)
        scroll.frame = CGRect(x:r.minX,y:r.minY+87,width:r.width,height:max(1,r.height-158-(gift.isHidden ? 0:52)))
        guard previousSize != scroll.bounds.size else {return}
        previousSize = scroll.bounds.size
        scroll.subviews.forEach{$0.removeFromSuperview()}
        routes.sublayers = nil
        let w = r.width
        let chapterHeight:CGFloat = 900
        func point(_ n:Int)->CGPoint {
            let chapter = (n-1)/10, index = (n-1)%10
            let dx = sin(CGFloat(index)*CGFloat.pi/3+CGFloat(chapter)*0.7)*min(107,w*0.29)
            return CGPoint(x:w/2+dx,y:CGFloat(chapter)*chapterHeight+CGFloat(index*73+180))
        }
        scroll.contentSize = CGSize(width:w,height:CGFloat(Campaign.chapters.count)*chapterHeight-40)
        routes.frame = CGRect(origin:.zero,size:scroll.contentSize)
        for (i,name) in Campaign.chapters.enumerated(){
            let cardWidth = min(w-40,410)
            let tint = chapterColors[i%chapterColors.count]
            let card = JourneyPlanet(chapter:i%chapterColors.count,tint:tint)
            card.frame = CGRect(x:(w-cardWidth)/2,y:CGFloat(i)*chapterHeight+14,width:cardWidth,height:112)
            card.layer.cornerRadius = 22
            card.clipsToBounds = true
            let title = UILabel(frame:CGRect(x:18,y:35,width:cardWidth-113,height:26))
            title.text = name
            title.adjustsFontSizeToFitWidth = true
            title.minimumScaleFactor = 0.78
            title.textColor = .white
            title.font = .systemFont(ofSize:23,weight:.heavy)
            let subtitle = UILabel(frame:CGRect(x:18,y:65,width:cardWidth-100,height:18))
            subtitle.text = "Levels \(i*10+1)–\((i+1)*10)"
            subtitle.textColor = tint
            subtitle.font = .monospacedDigitSystemFont(ofSize:13,weight:.semibold)
            card.addSubview(title)
            card.addSubview(subtitle)
            scroll.addSubview(card)
        }
        for n in 1...Campaign.count {
            let p = point(n)
            let tint = chapterColors[(n-1)/10%chapterColors.count]
            let finale = n%10==0, hard = Campaign.tier(n) == .hard
            let done = n<=cleared, active = !done && n==nextLevel
            if n%10 != 0 {
                let q = point(n+1)
                let line = UIBezierPath()
                line.move(to:p)
                line.addCurve(to:q,controlPoint1:CGPoint(x:p.x,y:p.y+40),controlPoint2:CGPoint(x:q.x,y:q.y-40))
                let road = CAShapeLayer()
                road.path = line.cgPath
                road.fillColor = nil
                road.strokeColor = (done ? tint : tint.withAlphaComponent(0.40)).cgColor
                road.lineWidth = done ? 4:3
                road.lineCap = .round
                if !done {road.lineDashPattern = [3,8]}
                routes.addSublayer(road)
            }
            let tile = UIButton(type:.custom)
            let diameter:CGFloat = active ? 64:finale ? 60:50
            tile.bounds = CGRect(x:0,y:0,width:diameter,height:diameter)
            tile.center = p
            tile.layer.cornerRadius = diameter/2
            tile.layer.borderWidth = active ? 3:1.5
            tile.layer.borderColor = (active ? UIColor.white : tint.withAlphaComponent(finale ? 0.9:0.44)).cgColor
            tile.backgroundColor = done ? tint : active ? .systemYellow : ink
            tile.layer.shadowOffset = CGSize(width:0,height:5)
            tile.layer.shadowRadius = 0
            tile.layer.shadowOpacity = 0.35
            tile.setTitle(String(n),for:.normal)
            tile.titleLabel?.font = .systemFont(ofSize:active ? 25:20,weight:.heavy)
            tile.setTitleColor(n<=nextLevel ? ink:.lightGray,for:.normal)
            tile.isEnabled = n<=nextLevel
            tile.accessibilityLabel = "Level \(n), "+Level.title(n)+(done ? ", completed":active ? ", next":", locked")+(hard ? ", hard":"")
            tile.addAction(UIAction { [weak self] _ in
                guard let self else {return}
                self.finish(n==self.playing ? nil:n)
            },for:.touchUpInside)
            let badge = UIImageView(image:UIImage(systemName:done ? "checkmark.circle.fill":active ? "sparkle":finale ? "flag.fill":hard ? "flame.fill":"lock.fill"))
            badge.tintColor = active ? .systemYellow:hard && !done ? .systemOrange:.white
            badge.backgroundColor = ink
            badge.layer.cornerRadius = 10
            badge.frame = CGRect(x:diameter-17,y:0,width:20,height:20)
            badge.contentMode = .center
            tile.addSubview(badge)
            scroll.addSubview(tile)
        }
        let chapterTop = CGFloat((nextLevel-1)/10)*chapterHeight
        let offset = max(chapterTop,point(nextLevel).y-scroll.bounds.height*0.68)
        scroll.contentOffset.y = max(0,min(offset,scroll.contentSize.height-scroll.bounds.height))
    }
}

// Small illustrations stay sharp on every phone size and match the game's star field.
private final class JourneyPlanet:UIView {
    let chapter:Int
    let tint:UIColor

    init(chapter:Int,tint:UIColor){
        self.chapter = chapter
        self.tint = tint
        super.init(frame:.zero)
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder:NSCoder){fatalError("Use init(chapter:tint:)")}

    override func draw(_ rect:CGRect){
        guard let context = UIGraphicsGetCurrentContext() else {return}
        let space = CGColorSpaceCreateDeviceRGB()
        let background = [UIColor(red:0.08,green:0.13,blue:0.26,alpha:1).cgColor,
                          tint.withAlphaComponent(0.32).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace:space,colors:background,locations:nil){
            context.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:bounds.maxX,y:bounds.midY),
                                       options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        }
        for i in 0..<23 {
            let x = 12+CGFloat((i*77+chapter*11)%307)/307*(bounds.width-24)
            let y = 7+CGFloat((i*29)%96)
            tint.withAlphaComponent(i%4==0 ? 0.74:0.28).setFill()
            let size:CGFloat = i%4==0 ? 3:1.5
            context.fillEllipse(in:CGRect(x:x,y:y,width:size,height:size))
        }
        let center = CGPoint(x:bounds.maxX-54,y:bounds.midY)
        let disk = CGRect(x:center.x-32,y:center.y-32,width:64,height:64)
        let planet = UIBezierPath(ovalIn:disk)
        context.saveGState()
        context.setShadow(offset:.zero,blur:16,color:tint.withAlphaComponent(0.55).cgColor)
        tint.setFill()
        planet.fill()
        context.restoreGState()
        context.saveGState()
        planet.addClip()
        let colors = [UIColor.white.cgColor,tint.cgColor,UIColor(red:0.10,green:0.09,blue:0.28,alpha:1).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace:space,colors:colors,locations:[0,0.43,1]){
            context.drawLinearGradient(gradient,start:CGPoint(x:disk.minX,y:disk.minY),end:CGPoint(x:disk.maxX,y:disk.maxY),options:[])
        }
        if chapter==2 || chapter==4 {
            for i in 0..<7 {
                let radius = CGFloat(4+i%3*3)
                UIColor.black.withAlphaComponent(0.14).setFill()
                let x = disk.minX+CGFloat(7+(i*19)%51)
                let y = disk.minY+CGFloat(8+(i*17)%49)
                context.fillEllipse(in:CGRect(x:x,y:y,width:radius,height:radius))
            }
        } else {
            for i in 0..<5 {
                let y = disk.minY+CGFloat(8+i*12)
                let band = UIBezierPath()
                band.move(to:CGPoint(x:disk.minX,y:y+14))
                band.addQuadCurve(to:CGPoint(x:disk.maxX,y:y-12),controlPoint:CGPoint(x:center.x+5,y:y+11))
                UIColor.white.withAlphaComponent(i.isMultiple(of:2) ? 0.30:0.14).setStroke()
                band.lineWidth = CGFloat(3+i%3*2)
                band.stroke()
            }
        }
        context.restoreGState()
        if chapter==1 || chapter==3 {
            context.saveGState()
            context.translateBy(x:center.x,y:center.y)
            context.rotate(by:-0.43)
            let ring = UIBezierPath(arcCenter:.zero,radius:46,startAngle:0,endAngle:.pi,clockwise:true)
            context.scaleBy(x:1,y:0.33)
            tint.withAlphaComponent(0.92).setStroke()
            ring.lineWidth = 9
            ring.stroke()
            context.restoreGState()
        }
        tint.setFill()
        context.fillEllipse(in:CGRect(x:center.x-42,y:center.y+27,width:9,height:9))
    }
}
