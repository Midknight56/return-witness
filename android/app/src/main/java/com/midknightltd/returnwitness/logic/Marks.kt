package com.midknightltd.returnwitness.logic

fun createMark(fields: MarkFields): Mark = Mark.create(fields)

fun setMarkStatus(mark: Mark, status: MarkStatus, actor: String): Mark =
    mark.setMarkStatus(status, actor)
