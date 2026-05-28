import Foundation

/// 项目码生成器
struct CodeGenerator {

    /// 可用字符集 (排除易混淆字符: 0/O, 1/I/L)
    private static let charset = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    /// 生成一个6位随机项目码
    static func generate(length: Int = Constants.ProjectCode.length) -> String {
        String((0..<length).map { _ in charset.randomElement()! })
    }

    /// 验证项目码格式
    static func isValid(_ code: String) -> Bool {
        let validChars = Set(Constants.ProjectCode.charset)
        return code.count == Constants.ProjectCode.length
            && code.allSatisfy { validChars.contains($0) }
    }

    /// 格式化显示 (每3位一组)
    static func formatted(_ code: String) -> String {
        guard code.count == 6 else { return code }
        let index = code.index(code.startIndex, offsetBy: 3)
        return "\(code[..<index])-\(code[index...])"
    }
}
