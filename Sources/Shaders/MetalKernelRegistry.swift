import CoreImage
import Foundation

final class MetalKernelRegistry {
    static let shared = MetalKernelRegistry()

    let lightroomToneMap: CIColorKernel?
    let hsl8ChannelMixer: CIColorKernel?
    let dehazeAndFade: CIColorKernel?
    let splitToneGrading: CIColorKernel?
    let vignetteAndGrain: CIColorKernel?

    private init() {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "metallib"),
              let data = try? Data(contentsOf: url) else {
            self.lightroomToneMap = nil
            self.hsl8ChannelMixer = nil
            self.dehazeAndFade = nil
            self.splitToneGrading = nil
            self.vignetteAndGrain = nil
            return
        }
        self.lightroomToneMap = try? CIColorKernel(functionName: "lightroomToneMap", fromMetalLibraryData: data)
        self.hsl8ChannelMixer = try? CIColorKernel(functionName: "hsl8ChannelMixer", fromMetalLibraryData: data)
        self.dehazeAndFade = try? CIColorKernel(functionName: "dehazeAndFade", fromMetalLibraryData: data)
        self.splitToneGrading = try? CIColorKernel(functionName: "splitToneGrading", fromMetalLibraryData: data)
        self.vignetteAndGrain = try? CIColorKernel(functionName: "vignetteAndGrain", fromMetalLibraryData: data)
    }
}
