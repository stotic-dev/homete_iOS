//
//  ProfileImageCropTest.swift
//  LocalPackage
//

@testable import HometeModel
import Testing

struct ProfileImageCropTest {

    @Test("最初は、枠を短辺いっぱいの大きさにして画像の真ん中に置く")
    func initial() {
        // Act

        let actual = ProfileImageCrop(imageWidth: 400, imageHeight: 300)

        // Assert

        #expect(CropOutcome(actual) == CropOutcome(
            crop: ProfileImageCrop(storedImageWidth: 400, imageHeight: 300, zoom: 1, centerX: 200, centerY: 150),
            side: 300,
            originX: 50,
            originY: 0
        ))
    }

    @Test("拡大すると、枠の中心を保ったまま枠が小さくなる")
    func zoomed() {
        // Act

        let actual = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: 2)

        // Assert

        #expect(CropOutcome(actual) == CropOutcome(
            crop: ProfileImageCrop(storedImageWidth: 400, imageHeight: 300, zoom: 2, centerX: 200, centerY: 150),
            side: 150,
            originX: 125,
            originY: 75
        ))
    }

    @Test(
        "拡大率は、枠が短辺いっぱいの1倍から上限までに丸める",
        arguments: [(0.5, 1.0), (100.0, ProfileImageCrop.maxZoom)] as [(Double, Double)]
    )
    func zoomClamped(factor: Double, expectedZoom: Double) {
        // Act

        let actual = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: factor)

        // Assert

        #expect(actual == ProfileImageCrop(
            storedImageWidth: 400,
            imageHeight: 300,
            zoom: expectedZoom,
            centerX: 200,
            centerY: 150
        ))
    }

    @Test("動かすと、画像からはみ出さないところで止める")
    func movedClamped() {
        // Arrange

        let crop = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: 2)

        // Act

        let actual = crop.moved(x: 1000, y: -1000)

        // Assert

        #expect(actual == ProfileImageCrop(storedImageWidth: 400, imageHeight: 300, zoom: 2, centerX: 325, centerY: 75))
    }

    @Test("縮小して枠が大きくなっても、画像からはみ出さないよう中心を寄せる")
    func zoomOutKeepsInside() {
        // Arrange

        let crop = ProfileImageCrop(imageWidth: 400, imageHeight: 300).zoomed(by: 2).moved(x: 1000, y: 1000)

        // Act

        let actual = crop.zoomed(by: 0.5)

        // Assert

        #expect(actual == ProfileImageCrop(
            storedImageWidth: 400,
            imageHeight: 300,
            zoom: 1,
            centerX: 250,
            centerY: 150
        ))
    }

}

private extension ProfileImageCropTest {

    /// 範囲と、そこから求めた枠の大きさ・位置
    struct CropOutcome: Equatable {

        let crop: ProfileImageCrop
        let side: Double
        let originX: Double
        let originY: Double

        init(crop: ProfileImageCrop, side: Double, originX: Double, originY: Double) {
            self.crop = crop
            self.side = side
            self.originX = originX
            self.originY = originY
        }

        init(_ crop: ProfileImageCrop) {
            self.init(crop: crop, side: crop.side, originX: crop.originX, originY: crop.originY)
        }

    }

}
