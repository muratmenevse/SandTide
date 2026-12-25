import UIKit

/// Shows the brand while local tuning, Metal pipelines, and the first level load.
/// Advertising and wallet network requests do not delay the playable screen.
final class StartupController:UIViewController {
    private let mark = UIImageView(image:UIImage(named:"LaunchMark"))
    private let titleLabel = UILabel()
    private let status = UILabel()
    private let retry = GameMenuButton(symbol:"arrow.clockwise",label:"Try loading again")
    private let dots = UIStackView()
    private var preparing = false

    override var prefersStatusBarHidden:Bool {true}

    override func viewDidLoad(){
        super.viewDidLoad()
        view.backgroundColor = UIColor(red:0.043,green:0.090,blue:0.204,alpha:1)
        mark.contentMode = .scaleAspectFit
        titleLabel.text = "SAND TIDE"
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize:34,weight:.heavy)
        titleLabel.textAlignment = .center
        status.text = "Preparing your next tide…"
        status.textColor = UIColor(red:0.65,green:0.79,blue:0.94,alpha:1)
        status.font = .systemFont(ofSize:15,weight:.medium)
        status.textAlignment = .center
        status.numberOfLines = 2
        dots.axis = .horizontal
        dots.spacing = 9
        dots.alignment = .center
        for color in [UIColor.systemTeal,.systemPink,.systemYellow] {
            let dot = UIView()
            dot.backgroundColor = color
            dot.layer.cornerRadius = 4
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.widthAnchor.constraint(equalToConstant:8).isActive = true
            dot.heightAnchor.constraint(equalToConstant:8).isActive = true
            dots.addArrangedSubview(dot)
        }
        retry.isHidden = true
        retry.addAction(UIAction { [weak self] _ in self?.prepareGame() },for:.touchUpInside)
        for child in [mark,titleLabel,status,dots,retry] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            mark.centerXAnchor.constraint(equalTo:safe.centerXAnchor),
            mark.centerYAnchor.constraint(equalTo:safe.centerYAnchor,constant:-44),
            mark.widthAnchor.constraint(equalToConstant:164),
            mark.heightAnchor.constraint(equalTo:mark.widthAnchor),
            titleLabel.topAnchor.constraint(equalTo:mark.bottomAnchor,constant:26),
            titleLabel.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:20),
            titleLabel.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-20),
            status.topAnchor.constraint(equalTo:titleLabel.bottomAnchor,constant:16),
            status.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:24),
            status.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-24),
            dots.topAnchor.constraint(equalTo:status.bottomAnchor,constant:16),
            dots.centerXAnchor.constraint(equalTo:safe.centerXAnchor),
            retry.topAnchor.constraint(equalTo:dots.bottomAnchor,constant:18),
            retry.centerXAnchor.constraint(equalTo:safe.centerXAnchor),
            retry.widthAnchor.constraint(equalToConstant:54),
            retry.heightAnchor.constraint(equalToConstant:48)
        ])
        NotificationCenter.default.addObserver(self,selector:#selector(updateMotion),
            name:UIAccessibility.reduceMotionStatusDidChangeNotification,object:nil)
        updateMotion()
    }

    override func viewDidAppear(_ animated:Bool){
        super.viewDidAppear(animated)
        prepareGame()
    }

    @objc private func updateMotion(){
        for (index,dot) in dots.arrangedSubviews.enumerated() {
            dot.layer.removeAllAnimations()
            guard !UIAccessibility.isReduceMotionEnabled else {continue}
            let pulse = CABasicAnimation(keyPath:"opacity")
            pulse.fromValue = 0.35
            pulse.toValue = 1
            pulse.duration = 0.6
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.beginTime = CACurrentMediaTime()+Double(index)*0.14
            dot.layer.add(pulse,forKey:"loading")
        }
    }

    private func prepareGame(){
        guard !preparing else {return}
        preparing = true
        retry.isHidden = true
        dots.isHidden = false
        status.text = "Preparing your next tide…"
        // Yield to display the loading UI before synchronous local preparation.
        DispatchQueue.main.async { [weak self] in
            guard let self,let window = self.view.window else {return}
            ServerWallet.prepare()
            SandAnalytics.shared.configure()
            guard let game = GameController(bundle:.main) else {
                self.preparing = false
                self.status.text = "Your tide could not load.\nTap below to try again."
                self.dots.isHidden = true
                self.retry.isHidden = false
                UIAccessibility.post(notification:.screenChanged,argument:self.status)
                return
            }
            game.loadViewIfNeeded()
            window.rootViewController = game
            if UIApplication.shared.applicationState == .active {
                game.returnToApp()
                AdMobProvider.shared.prepare(from:game)
            }
        }
    }

    deinit {NotificationCenter.default.removeObserver(self)}
}
