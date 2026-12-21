import Foundation

/// Bounded arithmetic grammar for pasted school expressions. No scripts, network calls or dynamic evaluation.
public struct StudyExpression: Sendable {
    /// Reject oversized selections and unsupported syntax before plotting.
    public enum Failure: Error, Equatable, Sendable { case unsupported, tooLong }
    private let left: Term
    private let right: Term?

    public init(_ raw: String) throws {
        guard raw.count <= 256 else { throw Failure.tooLong }
        let text = raw.lowercased().replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "·", with: "*")
            .replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "²", with: "^2")
            .replacingOccurrences(of: "³", with: "^3").replacingOccurrences(of: "π", with: "pi")
            .replacingOccurrences(of: "√", with: "sqrt")
        var parts = text.components(separatedBy: "=")
        guard parts.count <= 2 else { throw Failure.unsupported }
        if parts.count == 2, ["y", "f(x)"].contains(parts[0].filter { !$0.isWhitespace }) { parts.removeFirst() }
        var first = Parser(chars: Array(parts[0]))
        left = try first.parse()
        if parts.count == 2 {
            var second = Parser(chars: Array(parts[1]))
            right = try second.parse()
        } else { right = nil }
    }

    public var isEquation: Bool { right != nil }

    public func value(at x: Double, other: Bool = false) -> Double? {
        guard let term = other ? right : left else { return nil }
        let v = term.evaluate(x)
        return v.isFinite ? v : nil
    }

    public static func display(_ value: Double) -> String {
        value.isFinite ? String(format: "%.8g", value == 0 ? 0 : value) : "undefined"
    }

    /// Solve affine and quadratic equations by collecting powers, with a numerical trace for general functions.
    public func steps(at x: Double) -> [String] {
        let show = Self.display
        if let right, let p = Term.op("-", left, right).polynomial, p.allSatisfy(\.isFinite) {
            let a = p[2], b = p[1], c = p[0]
            if a == 0 {
                if b == 0 { return [c == 0 ? "Both sides are equal for every x." : "The x terms cancel. No solution."] }
                return ["Collect the x terms and constants.", "\(show(b))x = \(show(-c))",
                        "Divide both sides by \(show(b)).", "x = \(show(-c / b))"]
            }
            let d = b * b - 4 * a * c
            var lines = ["Move all terms to the left and collect powers.",
                         "a = \(show(a)), b = \(show(b)), c = \(show(c))",
                         "D = b² − 4ac = \(show(d))"]
            if !d.isFinite { lines.append("These values are too large."); return lines }
            if d < 0 { lines.append("D is negative. There are no real roots."); return lines }
            lines.append("x = (−b ± √D) / (2a)")
            let q = -0.5 * (b + (b < 0 ? -sqrt(d) : sqrt(d)))
            lines.append(d == 0 ? "x = \(show(-b / (2*a)))" : "x = \(show(q / a)) or \(show(c / q))")
            return lines
        }
        var lines = ["Substitute x = \(show(x))."]
        left.trace(x, into: &lines)
        lines.append("\(right == nil ? "Result" : "Left side") = \(show(left.evaluate(x)))")
        if let right {
            right.trace(x, into: &lines)
            lines.append("Right side = \(show(right.evaluate(x)))")
            lines.append("Solutions occur where the two curves intersect.")
        }
        return lines
    }

    private indirect enum Term: Sendable {
        case number(Double), x, function(String, Term), op(Character, Term, Term)

        func evaluate(_ x: Double) -> Double {
            switch self {
            case .x: return x
            case .number(let value): return value
            case .function(let fn, let input):
                let value = input.evaluate(x)
                switch fn {
                case "sqrt": return sqrt(value)
                case "sin": return sin(value)
                case "cos": return cos(value)
                case "tan": return tan(value)
                case "abs": return abs(value)
                case "ln": return log(value)
                case "log": return log10(value)
                default: return exp(value)
                }
            case .op(let sign, let lhs, let rhs):
                let a = lhs.evaluate(x), b = rhs.evaluate(x)
                guard a.isFinite, b.isFinite else { return .nan }
                switch sign {
                case "+": return a + b
                case "-": return a - b
                case "*": return a * b
                case "/": return b == 0 ? .nan : a / b
                default: return pow(a, b)
                }
            }
        }

        func trace(_ x: Double, into lines: inout [String]) {
            let show = StudyExpression.display
            switch self {
            case .function(let fn, let arg):
                arg.trace(x, into: &lines)
                lines.append("\(fn)(\(show(arg.evaluate(x)))) = \(show(evaluate(x)))")
            case .op(let sign, let a, let b):
                a.trace(x, into: &lines)
                b.trace(x, into: &lines)
                lines.append("(\(show(a.evaluate(x)))) \(sign) (\(show(b.evaluate(x)))) = \(show(evaluate(x)))")
            default: break
            }
        }

        var polynomial: [Double]? {
            switch self {
            case .number(let v): return [v, 0, 0]
            case .x: return [0, 1, 0]
            case .function: return nil
            case .op(let sign, let lhs, let rhs):
                guard let a = lhs.polynomial, let b = rhs.polynomial else { return nil }
                let scalar = b[1] == 0 && b[2] == 0
                switch sign {
                case "+": return zip(a, b).map(+)
                case "-": return zip(a, b).map(-)
                case "*" where a[2]*b[2] == 0 && a[1]*b[2] == 0 && a[2]*b[1] == 0:
                    return [a[0]*b[0], a[0]*b[1] + a[1]*b[0], a[1]*b[1] + a[2]*b[0] + a[0]*b[2]]
                case "/" where scalar && b[0] != 0: return a.map { $0 / b[0] }
                case "^" where scalar && b[0] == 2 && a[2] == 0: return [a[0]*a[0], 2*a[0]*a[1], a[1]*a[1]]
                default: return nil
                }
            }
        }
    }

    private struct Parser {
        let chars: [Character]
        var index = 0
        var current: Character? { index < chars.count ? chars[index] : nil }
        mutating func skip() { while current?.isWhitespace == true { index += 1 } }

        mutating func parse() throws -> Term {
            let result = try expression(0)
            skip()
            guard current == nil else { throw Failure.unsupported }
            return result
        }

        mutating func expression(_ minimum: Int) throws -> Term {
            skip()
            guard let c = current else { throw Failure.unsupported }
            var result: Term
            if c == "-" || c == "+" {
                index += 1
                let operand = try expression(3)
                result = c == "-" ? .op("*", .number(-1), operand) : operand
            } else if c.isNumber || c == "." {
                let start = index
                while current?.isNumber == true || current == "." { index += 1 }
                guard let v = Double(String(chars[start..<index])), v.isFinite else { throw Failure.unsupported }
                result = .number(v)
            } else if c == "(" {
                result = try group()
            } else if c == "x" {
                index += 1
                result = .x
            } else {
                let start = index
                while current?.isLetter == true { index += 1 }
                let name = String(chars[start..<index])
                switch name {
                case "pi": result = .number(.pi)
                case "e": result = .number(exp(1))
                case "sin", "cos", "tan", "sqrt", "abs", "ln", "log", "exp":
                    result = .function(name, try group())
                default: throw Failure.unsupported
                }
            }
            while true {
                skip()
                guard let op = current else { break }
                let implicit = op == "(" || op.isLetter
                let sign: Character = implicit ? "*" : op
                let power: Int
                switch sign {
                case "+", "-": power = 1
                case "*", "/": power = 2
                case "^": power = 3
                default: return result
                }
                if power < minimum { break }
                if !implicit { index += 1 }
                result = .op(sign, result, try expression(sign == "^" ? power : power + 1))
            }
            return result
        }

        mutating func group() throws -> Term {
            skip()
            guard current == "(" else { throw Failure.unsupported }
            index += 1
            let value = try expression(0)
            skip()
            guard current == ")" else { throw Failure.unsupported }
            index += 1
            return value
        }
    }
}
