"""测试游戏规则：check_word 函数"""
import pytest

from main import check_word


def test_valid_word():
    # 上一个词 apple 以 e 结尾，egg 以 e 开头，是真单词，没用过 → 通过
    assert check_word("egg", ["apple"]) is None


def test_wrong_first_letter():
    # dog 不是以 e 开头
    error = check_word("dog", ["apple"])
    assert "doesn't start with 'e'" in error


def test_too_short():
    # 至少要 3 个字母
    error = check_word("ex", ["apple"])
    assert "at least 3 letters" in error


def test_not_in_dictionary():
    # 词典里没有这个词
    error = check_word("eqwzx", ["apple"])
    assert "dictionary" in error


def test_repeated_word():
    # 上一个词 giraffe 以 e 结尾，egg 首字母对，但前面已经用过了
    error = check_word("egg", ["apple", "egg", "giraffe"])
    assert "already used" in error


# 一次测试好几种“不是纯字母”的输入
@pytest.mark.parametrize("word", ["egg1", "e-gg", "two words", ""])
def test_letters_only(word):
    error = check_word(word, ["apple"])
    assert "letters only" in error