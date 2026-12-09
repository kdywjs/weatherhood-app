import Foundation

extension HomeBackground {
    /// Staging coordinates use the day/night plate stretched to a 358 × 720 grid.
    /// Doorstep and inside points describe the path behind each entrance.
    var sceneLandmarks: WeatherSceneLandmarks? {
        switch self {
        case .cornerShop:
            .init(pavement: .init(pixelX: 179, pixelFeet: 568.8),
                  doorstep: .init(pixelX: 194, pixelFeet: 553), inside: .init(pixelX: 223, pixelFeet: 533),
                  doorRect: .init(x: 171, y: 400, width: 55, height: 140), hinge: .right)
        case .lampAlley:
            .init(pavement: .init(pixelX: 169, pixelFeet: 573),
                  doorstep: .init(pixelX: 223, pixelFeet: 487), inside: .init(pixelX: 205, pixelFeet: 475),
                  doorRect: .init(x: 207, y: 418, width: 23, height: 62), hinge: .left)
        case .hanokLane:
            .init(pavement: .init(pixelX: 173, pixelFeet: 575),
                  doorstep: .init(pixelX: 232, pixelFeet: 556), inside: .init(pixelX: 260, pixelFeet: 540),
                  doorRect: .init(x: 215, y: 415, width: 44, height: 130), hinge: .right)
        case .jejuLane:
            .init(pavement: .init(pixelX: 167, pixelFeet: 564),
                  doorstep: .init(pixelX: 271, pixelFeet: 497), inside: .init(pixelX: 300, pixelFeet: 479),
                  doorRect: .init(x: 265, y: 398, width: 33, height: 85), hinge: .right)
        case .bakery:
            .init(pavement: .init(pixelX: 157, pixelFeet: 558),
                  doorstep: .init(pixelX: 121, pixelFeet: 527), inside: .init(pixelX: 99, pixelFeet: 513),
                  doorRect: .init(x: 99, y: 417, width: 45, height: 98), hinge: .left)
        case .bookshop:
            .init(pavement: .init(pixelX: 182, pixelFeet: 563),
                  doorstep: .init(pixelX: 282, pixelFeet: 535), inside: .init(pixelX: 322, pixelFeet: 516),
                  doorRect: .init(x: 242, y: 416, width: 84, height: 105), hinge: .right)
        case .myeongdong:
            // The narrow pink glazed leaf sits left of the display window, below the striped awning.
            .init(pavement: .init(pixelX: 168, pixelFeet: 561),
                  doorstep: .init(pixelX: 108, pixelFeet: 537), inside: .init(pixelX: 96, pixelFeet: 522),
                  doorRect: .init(x: 94, y: 451, width: 27, height: 77), hinge: .left)
        case .seongsu:
            .init(pavement: .init(pixelX: 165, pixelFeet: 562),
                  doorstep: .init(pixelX: 190, pixelFeet: 547), inside: .init(pixelX: 173, pixelFeet: 528),
                  doorRect: .init(x: 174, y: 447, width: 27, height: 88), hinge: .left)
        case .florist:
            .init(pavement: .init(pixelX: 153, pixelFeet: 588),
                  doorstep: .init(pixelX: 114, pixelFeet: 577), inside: .init(pixelX: 83, pixelFeet: 563),
                  doorRect: .init(x: 82, y: 405, width: 69, height: 167), hinge: .left)
        case .recordShop:
            .init(pavement: .init(pixelX: 160, pixelFeet: 601),
                  doorstep: .init(pixelX: 246, pixelFeet: 590), inside: .init(pixelX: 276, pixelFeet: 575),
                  doorRect: .init(x: 215, y: 411, width: 62, height: 169), hinge: .right)
        case .laundromat:
            .init(pavement: .init(pixelX: 166, pixelFeet: 592),
                  doorstep: .init(pixelX: 119, pixelFeet: 581), inside: .init(pixelX: 85, pixelFeet: 566),
                  doorRect: .init(x: 85, y: 398, width: 69, height: 170), hinge: .left)
        case .bathhouse:
            .init(pavement: .init(pixelX: 173, pixelFeet: 588),
                  doorstep: .init(pixelX: 225, pixelFeet: 579), inside: .init(pixelX: 260, pixelFeet: 563),
                  doorRect: .init(x: 190, y: 399, width: 72, height: 168), hinge: .right)
        case .cinema:
            .init(pavement: .init(pixelX: 160, pixelFeet: 605),
                  doorstep: .init(pixelX: 174, pixelFeet: 601), inside: .init(pixelX: 144, pixelFeet: 589),
                  doorRect: .init(x: 143, y: 467, width: 65, height: 128), hinge: .left)
        case .postOffice:
            .init(pavement: .init(pixelX: 163, pixelFeet: 581),
                  doorstep: .init(pixelX: 256, pixelFeet: 570), inside: .init(pixelX: 230, pixelFeet: 551),
                  doorRect: .init(x: 230, y: 410, width: 57, height: 144), hinge: .left)
        case .potteryStudio:
            .init(pavement: .init(pixelX: 163, pixelFeet: 587),
                  doorstep: .init(pixelX: 148, pixelFeet: 578), inside: .init(pixelX: 119, pixelFeet: 563),
                  doorRect: .init(x: 119, y: 402, width: 64, height: 165), hinge: .left)
        case .harborTackle:
            .init(pavement: .init(pixelX: 166, pixelFeet: 589),
                  doorstep: .init(pixelX: 261, pixelFeet: 577), inside: .init(pixelX: 230, pixelFeet: 563),
                  doorRect: .init(x: 230, y: 391, width: 67, height: 176), hinge: .left)
        case .rangerLodge:
            .init(pavement: .init(pixelX: 170, pixelFeet: 580),
                  doorstep: .init(pixelX: 158, pixelFeet: 565), inside: .init(pixelX: 193, pixelFeet: 550),
                  doorRect: .init(x: 121, y: 387, width: 74, height: 165), hinge: .right)
        case .seasideCafe:
            .init(pavement: .init(pixelX: 175, pixelFeet: 580),
                  doorstep: .init(pixelX: 248, pixelFeet: 565), inside: .init(pixelX: 215, pixelFeet: 551),
                  doorRect: .init(x: 214, y: 370, width: 69, height: 185), hinge: .left)
        case .stationOffice:
            .init(pavement: .init(pixelX: 176, pixelFeet: 578),
                  doorstep: .init(pixelX: 161, pixelFeet: 570), inside: .init(pixelX: 134, pixelFeet: 557),
                  doorRect: .init(x: 133, y: 410, width: 58, height: 149), hinge: .left)
        case .cycleWorkshop:
            .init(pavement: .init(pixelX: 172, pixelFeet: 613),
                  doorstep: .init(pixelX: 260, pixelFeet: 604), inside: .init(pixelX: 227, pixelFeet: 590),
                  doorRect: .init(x: 226, y: 424, width: 70, height: 169), hinge: .left)
        case .planet, .bambooGrove, .riverside, .seaside, .railwayStop, .observatory, .market, .busStop:
            nil
        }
    }

    static var selectable: [Self] { allCases.filter { $0.sceneLandmarks != nil } }

    static func restored(from raw: String?) -> Self {
        guard let raw, let background = Self(rawValue: raw), background.sceneLandmarks != nil else { return .cornerShop }
        return background
    }
}
