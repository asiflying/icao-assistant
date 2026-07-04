#!/usr/bin/env python3
"""
阿思ICAO助手 - 数据预处理脚本

功能：
1. 读取 Excel 文件，解析721条有效句子数据
2. 去除英文原文末尾的 \n 等多余空白
3. 生成 sentences.json 保存到 assets/data/
4. 从 opus 目录拷贝721个对应的 .opus 文件到 assets/audio/
5. 输出处理统计信息

依赖：openpyxl (pip install openpyxl)
"""

import json
import os
import shutil
import sys

import openpyxl

# ==================== 路径配置 ====================
# Excel 文件路径
EXCEL_PATH = r'E:\ICAO Helper\docx\文件 中文 英文对照表.xlsx'
# opus 音频源目录
OPUS_SOURCE_DIR = r'E:\ICAO Helper\opus'
# 项目根目录（脚本所在目录的上级）
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
# 输出目录
ASSETS_DATA_DIR = os.path.join(PROJECT_ROOT, 'assets', 'data')
ASSETS_AUDIO_DIR = os.path.join(PROJECT_ROOT, 'assets', 'audio')
# JSON 输出路径
JSON_OUTPUT_PATH = os.path.join(ASSETS_DATA_DIR, 'sentences.json')


def parse_excel():
    """解析 Excel 文件，提取有效句子数据。

    Returns:
        list[dict]: 有效的句子数据列表
    """
    wb = openpyxl.load_workbook(EXCEL_PATH, read_only=True)
    ws = wb.active

    sentences = []
    total_rows = 0
    skipped_rows = 0

    for row in ws.iter_rows(min_row=2, values_only=True):
        total_rows += 1

        # 读取各列数据
        blue_book_order = row[0] if len(row) > 0 else None
        level_order = row[1] if len(row) > 1 else None
        level = row[2] if len(row) > 2 else None
        english_text = row[3] if len(row) > 3 else None
        chinese_text = row[4] if len(row) > 4 else None

        # 过滤无效行：小蓝本顺序或英文原文为空
        if blue_book_order is None or english_text is None:
            skipped_rows += 1
            continue
        if str(blue_book_order).strip() == '' or str(english_text).strip() == '':
            skipped_rows += 1
            continue

        # 类型转换与文本清理
        blue_book_order = int(blue_book_order)
        level_order = int(level_order) if level_order is not None else 0
        level = int(level) if level is not None else 0
        english_text = str(english_text).rstrip('\n').rstrip('\r').strip()
        chinese_text = str(chinese_text).strip() if chinese_text is not None else ''

        sentences.append({
            'blueBookOrder': blue_book_order,
            'levelOrder': level_order,
            'level': level,
            'englishText': english_text,
            'chineseText': chinese_text,
        })

    wb.close()
    return sentences, total_rows, skipped_rows


def generate_json(sentences):
    """生成 sentences.json 文件。

    Args:
        sentences: 句子数据列表
    """
    os.makedirs(ASSETS_DATA_DIR, exist_ok=True)
    with open(JSON_OUTPUT_PATH, 'w', encoding='utf-8') as f:
        json.dump(sentences, f, ensure_ascii=False, indent=2)
    print(f'JSON 已生成: {JSON_OUTPUT_PATH} ({len(sentences)} 条记录)')


def copy_audio_files(sentences):
    """拷贝对应的 .opus 音频文件到 assets/audio/ 目录。

    Args:
        sentences: 句子数据列表

    Returns:
        tuple: (拷贝成功数, 缺失文件数)
    """
    os.makedirs(ASSETS_AUDIO_DIR, exist_ok=True)

    copied_count = 0
    missing_count = 0

    for sentence in sentences:
        blue_book_order = sentence['blueBookOrder']
        # 文件名：3位补零，如 001.opus
        audio_filename = f'{blue_book_order:03d}.opus'
        source_path = os.path.join(OPUS_SOURCE_DIR, audio_filename)
        dest_path = os.path.join(ASSETS_AUDIO_DIR, audio_filename)

        if os.path.exists(source_path):
            shutil.copy2(source_path, dest_path)
            copied_count += 1
        else:
            missing_count += 1
            print(f'警告: 音频文件缺失 - {source_path}')

    return copied_count, missing_count


def main():
    print('=' * 60)
    print('阿思ICAO助手 - 数据预处理脚本')
    print('=' * 60)

    # 检查源文件是否存在
    if not os.path.exists(EXCEL_PATH):
        print(f'错误: Excel 文件不存在 - {EXCEL_PATH}')
        sys.exit(1)
    if not os.path.exists(OPUS_SOURCE_DIR):
        print(f'错误: opus 音频目录不存在 - {OPUS_SOURCE_DIR}')
        sys.exit(1)

    print(f'\nExcel 文件: {EXCEL_PATH}')
    print(f'音频目录: {OPUS_SOURCE_DIR}')
    print(f'输出目录: {PROJECT_ROOT}\\assets')

    # 解析 Excel
    print('\n[1/3] 解析 Excel 文件...')
    sentences, total_rows, skipped_rows = parse_excel()
    print(f'  总数据行: {total_rows}')
    print(f'  有效行数: {len(sentences)}')
    print(f'  跳过行数: {skipped_rows}')

    # 生成 JSON
    print('\n[2/3] 生成 sentences.json...')
    generate_json(sentences)

    # 拷贝音频文件
    print('\n[3/3] 拷贝音频文件...')
    copied_count, missing_count = copy_audio_files(sentences)
    print(f'  拷贝成功: {copied_count}')
    print(f'  缺失文件: {missing_count}')

    # 统计等级分布
    level_dist = {}
    for s in sentences:
        level_dist[s['level']] = level_dist.get(s['level'], 0) + 1
    print(f'\n等级分布: {dict(sorted(level_dist.items()))}')

    print('\n' + '=' * 60)
    print('数据预处理完成!')
    print('=' * 60)


if __name__ == '__main__':
    main()
