import UIKit

/// The one coin in the game. Every balance, price and reward draws this art.
enum Coin {
    static let face = UIColor(red:1,green:0.80,blue:0.30,alpha:1)
    static let shine = UIColor(red:1,green:0.94,blue:0.61,alpha:1)
    static let edge = UIColor(red:0.72,green:0.40,blue:0.05,alpha:1)

    /// Draws the coin into `rect`. A flatter rect gives a coin lying down.
    static func draw(in rect:CGRect,context c:CGContext) {
        c.saveGState()
        defer {c.restoreGState()}
        c.translateBy(x:rect.midX,y:rect.midY)
        c.scaleBy(x:rect.width/20,y:rect.height/20)
        c.setFillColor(edge.cgColor)
        c.fillEllipse(in:CGRect(x:-10,y:-10,width:20,height:20))
        c.setFillColor(face.cgColor)
        c.fillEllipse(in:CGRect(x:-8.7,y:-8.7,width:17.4,height:17.4))
        c.setStrokeColor(shine.cgColor)
        c.setLineWidth(1.1)
        c.strokeEllipse(in:CGRect(x:-7.6,y:-7.6,width:15.2,height:15.2))
        for i in 0..<8 {
            let a = CGFloat(i) * .pi/4 - .pi/2, r:CGFloat = i.isMultiple(of:2) ? 6:2.3
            let p = CGPoint(x:cos(a)*r,y:sin(a)*r)
            if i==0 {c.move(to:p)} else {c.addLine(to:p)}
        }
        c.closePath()
        c.setFillColor(edge.cgColor)
        c.fillPath()
    }

    static func image(_ size:CGFloat)->UIImage {
        UIGraphicsImageRenderer(size:CGSize(width:size,height:size)).image {
            draw(in:CGRect(x:0,y:0,width:size,height:size),context:$0.cgContext)
        }.withRenderingMode(.alwaysOriginal)
    }

    /// Text in which every 🪙 becomes the game's coin, sized to the font.
    static func text(_ value:String,font:UIFont,color:UIColor)->NSAttributedString {
        let style:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color]
        let result = NSMutableAttributedString()
        let size = (font.pointSize*1.08).rounded()
        for (i,part) in value.components(separatedBy:"🪙").enumerated() {
            if i>0 {
                let icon = NSTextAttachment()
                icon.image = image(size)
                icon.bounds = CGRect(x:0,y:(font.capHeight-size)/2,width:size,height:size)
                let coin = NSMutableAttributedString(attachment:icon)
                coin.addAttributes(style,range:NSRange(location:0,length:coin.length))
                result.append(coin)
            }
            result.append(NSAttributedString(string:part,attributes:style))
        }
        return result
    }

    /// The same text for VoiceOver: "🪙 +20" is read as "+20 coins".
    static func spoken(_ value:String)->String {
        value.replacingOccurrences(of:"🪙 (\\+?[0-9][0-9.,]*[0-9]|\\+?[0-9])",with:"$1 coins",options:.regularExpression)
            .replacingOccurrences(of:"🪙 ",with:"")
    }
}
