import UIKit

final class GameMenuButton:UIButton {
    init(symbol:String,label:String){
        super.init(frame:.zero)
        var style = UIButton.Configuration.plain()
        style.image = UIImage(systemName:symbol)
        style.preferredSymbolConfigurationForImage = .init(pointSize:19,weight:.bold)
        style.baseForegroundColor = UIColor(red:0.82,green:0.93,blue:1,alpha:1)
        configuration = style
        accessibilityLabel = label
        backgroundColor = UIColor(red:0.13,green:0.23,blue:0.41,alpha:1)
        layer.borderColor = UIColor(red:0.34,green:0.54,blue:0.75,alpha:1).cgColor
        layer.borderWidth = 1
        layer.cornerRadius = 15
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.28
        layer.shadowOffset = CGSize(width:0,height:3)
        layer.shadowRadius = 0
    }

    required init?(coder:NSCoder){fatalError("Use init(symbol:label:)")}
}

final class GameMenu:UIView {
    enum Page {case pause,settings,analytics,hearts}

    let heading = UILabel()
    private let card = UIView()
    private let stack = UIStackView()
    private let scroll = UIScrollView()
    private let ink = UIColor(red:0.07,green:0.13,blue:0.25,alpha:1)
    private let mint = UIColor(red:0.43,green:0.96,blue:0.83,alpha:1)
    private let steel = UIColor(red:0.61,green:0.76,blue:0.91,alpha:1)

    init(frame:CGRect,page:Page,level:Int){
        super.init(frame:frame)
        backgroundColor = ink.withAlphaComponent(0.81)
        accessibilityViewIsModal = true
        card.backgroundColor = UIColor(red:0.11,green:0.19,blue:0.34,alpha:1)
        card.layer.cornerRadius = 27
        card.layer.borderWidth = 1
        card.layer.borderColor = steel.withAlphaComponent(0.44).cgColor
        addSubview(card)
        scroll.contentInsetAdjustmentBehavior = .never
        card.addSubview(scroll)
        scroll.addSubview(stack)
        for item in [card,scroll,stack] {item.translatesAutoresizingMaskIntoConstraints = false}
        stack.axis = .vertical
        stack.spacing = 10
        let height = scroll.heightAnchor.constraint(equalTo:stack.heightAnchor)
        height.priority = .defaultHigh
        let width = card.widthAnchor.constraint(equalTo:safeAreaLayoutGuide.widthAnchor,constant:-36)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo:safeAreaLayoutGuide.centerXAnchor),
            card.centerYAnchor.constraint(equalTo:safeAreaLayoutGuide.centerYAnchor),
            card.widthAnchor.constraint(lessThanOrEqualToConstant:360),
            card.widthAnchor.constraint(lessThanOrEqualTo:safeAreaLayoutGuide.widthAnchor,constant:-24),
            card.heightAnchor.constraint(lessThanOrEqualTo:safeAreaLayoutGuide.heightAnchor,constant:-20),
            width,height,
            scroll.topAnchor.constraint(equalTo:card.topAnchor,constant:20),
            scroll.bottomAnchor.constraint(equalTo:card.bottomAnchor,constant:-20),
            scroll.leadingAnchor.constraint(equalTo:card.leadingAnchor,constant:18),
            scroll.trailingAnchor.constraint(equalTo:card.trailingAnchor,constant:-18),
            stack.topAnchor.constraint(equalTo:scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo:scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo:scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo:scroll.contentLayoutGuide.trailingAnchor),
            stack.widthAnchor.constraint(equalTo:scroll.frameLayoutGuide.widthAnchor)
        ])
        heading.text = page == .pause ? "Paused":page == .settings ? "Settings":page == .hearts ? "Hearts":"Help improve the game"
        heading.textColor = .white
        heading.font = .systemFont(ofSize:page == .analytics ? 25:30,weight:.heavy)
        heading.numberOfLines = 2
        heading.textAlignment = .center
        heading.accessibilityTraits = .header
        let subtitle = UILabel()
        subtitle.text = page == .analytics ? "Your privacy choices":"Level \(level)  ·  \(Level.title(level))"
        subtitle.textColor = steel
        subtitle.textAlignment = .center
        subtitle.font = .systemFont(ofSize:15,weight:.semibold)
        stack.addArrangedSubview(heading)
        stack.addArrangedSubview(subtitle)
        stack.setCustomSpacing(18,after:subtitle)
    }

    required init?(coder:NSCoder){fatalError("Use init(frame:page:level:)")}

    func addText(_ text:String){
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.textColor = steel
        label.font = .systemFont(ofSize:15,weight:.medium)
        label.textAlignment = .center
        stack.addArrangedSubview(label)
    }

    private func addButton(_ text:String,icon:String,primary:Bool)->UIButton{
        let button = UIButton(type:.custom)
        var style = UIButton.Configuration.plain()
        style.title = text
        style.image = icon=="coin" ? Coin.image(22):UIImage(systemName:icon)
        style.imagePadding = 10
        style.baseForegroundColor = primary ? ink:.white
        style.contentInsets = NSDirectionalEdgeInsets(top:10,leading:14,bottom:10,trailing:14)
        style.titleTextAttributesTransformer = .init { original in
            var attributes = original
            attributes.font = .systemFont(ofSize:17,weight:.bold)
            return attributes
        }
        button.configuration = style
        button.backgroundColor = primary ? mint:ink
        button.layer.cornerRadius = 15
        button.layer.borderWidth = 1
        button.layer.borderColor = (primary ? mint:steel.withAlphaComponent(0.36)).cgColor
        button.heightAnchor.constraint(greaterThanOrEqualToConstant:49).isActive = true
        stack.addArrangedSubview(button)
        return button
    }

    func addAction(_ title:String,icon:String,primary:Bool = false,action:@escaping ()->Void){
        addButton(title,icon:icon,primary:primary)
            .addAction(UIAction { _ in action() },for:.touchUpInside)
    }

    func addToggle(_ title:String,icon:String,isOn:Bool,action:@escaping (Bool)->Void){
        var enabled = isOn
        let button = addButton(title,icon:icon,primary:false)
        button.accessibilityLabel = title
        let accent = mint
        func update(_ button:UIButton){
            button.configuration?.title = title + (enabled ? "  ·  On":"  ·  Off")
            button.configuration?.baseForegroundColor = enabled ? accent:.white
            button.accessibilityValue = enabled ? "On":"Off"
        }
        update(button)
        button.addAction(UIAction { [weak button] _ in
            enabled.toggle()
            if let button {update(button)}
            action(enabled)
        },for:.touchUpInside)
    }
}
