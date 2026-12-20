//
//  ProfileImageCropTest.swift
//  LocalPackage
//

import HometeModel
import Testing

struct ProfileImageCropTest {

    @Test("最初は、枠を短辺いっぱいの大きさにして画像の真ん中に置く")
    func initial() {
        // Act

        let actual = ProfileImageCrop(imageWidth: 400, imageHeight: 300)

        // Assert

        let frame: [Double] = [actual.side, actual.originX, actual.originY]
        #expect(frame == [300, 50, 0])
    }

    @Test("拡大すると、枠の中心を保ったまま枠が小さくなる")
    func zoomed() {
        // Act

        let actual = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: 2)

        // Assert

        #expect(actual == ProfileImageCrop(imageWidth: 400, imageHeight: 300, zoom: 2, centerX: 200, centerY: 150))
        let frame: [Double] = [actual.side, actual.originX, actual.originY]
        #expect(frame == [150, 125, 75])
    }

    @Test(
        "拡大率は、枠が短辺いっぱいの1倍から上限までに丸める",
        arguments: [(0.5, 1.0), (100.0, ProfileImageCrop.maxZoom)] as [(Double, Double)]
    )
    func zoomClamped(factor: Double, expected: Double) {
        // Act

        let actual = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: factor)

        // Assert

        #expect(actual.zoom == expected)
    }

    @Test("動かすと、画像からはみ出さないところで止める")
    func movedClamped() {
        // Arrange

        let crop = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: 2)

        // Act

        let actual = crop.moved(x: 1000, y: -1000)

        // Assert

        #expect(actual == ProfileImageCrop(imageWidth: 400, imageHeight: 300, zoom: 2, centerX: 325, centerY: 75))
    }

    @Test("縮小して枠が大きくなっても、画像からはみ出さないよう中心を寄せる")
    func zoomOutKeepsInside() {
        // Arrange

        let crop = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: 2).moved(x: 1000, y: 1000)

        // Act

        let actual = crop.zoomed(by: 0.5)

        // Assert

        #expect(actual == ProfileImageCrop(imageWidth: 400, imageHeight: 300, zoom: 1, centerX: 250, centerY: 150))
    }

}
