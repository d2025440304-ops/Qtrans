# QuickTranslate Translation Quality Specification

## 1. 核心目标

翻译质量优先于功能数量。

目标：

> 准确 + 自然 + 符合上下文。

不是逐词替换。

## 2. 输入分类

TranslationService 必须识别：
1. Word
2. Phrase
3. Sentence
4. Paragraph
5. Technical Text
6. Code Mixed Text

## 3. Word Mode

例如：

```text
concurrency
```

优先返回：
- Word
- IPA
- Part of Speech
- Primary Meaning
- Secondary Meaning
- Example
- Pronunciation

## 4. Sentence Mode

例如：

```text
How does virtual memory work?
```

输出自然中文：

```text
虚拟内存是如何工作的？
```

要求：
- 保持原意
- 不遗漏
- 不擅自添加
- 中文自然

## 5. Technical Mode

重点领域：
- Programming
- Computer Science
- Operating System
- Network
- Database
- C++
- Linux
- AI

例如：

```text
memory management
```

应该翻译成：

```text
内存管理
```

而不是“记忆管理”。

## 6. Code Preservation

如果输入：

```cpp
std::vector<int> v;
```

不能翻译代码。

如果输入：

```text
Use std::vector to manage dynamic arrays.
```

应该：

```text
使用 std::vector 管理动态数组。
```

保留：
- Code
- API
- Function Name
- Variable Name
- URL
- File Path
- Version
- Number

## 7. 上下文

长文本不能简单逐句独立翻译。

同一个技术术语在同一上下文中应保持一致。

## 8. Provider

TranslationService 不应该依赖具体 Provider。

架构：

```text
TranslationService
        ↓
TranslationProvider
        ↓
Provider A
Provider B
Provider C
AI Provider
```

方便比较：
- Accuracy
- Speed
- Cost
- Reliability

## 9. Provider 评价

重点指标：
- Accuracy
- Naturalness
- Technical Accuracy
- Latency
- Reliability
- Cost

不能只因为 API 快就选择质量差的 Provider。

## 10. AI Translation

如果使用 AI，要求：
- Preserve meaning
- Preserve formatting
- Preserve code
- Preserve technical terms
- Do not hallucinate
- Do not explain unless requested
- Do not omit information
- Do not add information

## 11. TranslationResult

至少包含：

```text
sourceText
sourceLanguage
targetLanguage
translatedText
provider
latency
timestamp
```

词典结果额外支持：

```text
phonetic
partOfSpeech
definitions
examples
audio
```

## 12. 错误处理

不要显示原始错误码。

用户看到的应该是可理解的信息，例如：

```text
翻译失败
请检查网络后重试
```

## 13. 翻译质量测试

必须建立 Translation Test Cases，覆盖：
- 普通英语
- 长句
- 俚语
- 技术英语
- C++
- Linux
- 网络
- 数据库
- Markdown
- Code Mixed Text
- 专有名词

翻译质量不能只靠开发者主观判断。
