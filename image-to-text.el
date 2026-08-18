;;; image-to-text.el --- Convert images to text -*- lexical-binding: t; -*-

;; Copyright (C) 2026  Lucas Quintana

;; Author: Lucas Quintana <lmq10@protonmail.com>
;; Maintainer: Lucas Quintana <lmq10@protonmail.com>
;; URL: https://github.com/lmq-10/image-to-text
;; Created: 2026-08-17
;; Version: 1.0.1
;; Package-Requires: ((emacs "28.1"))

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; This is a very simple wrapper for the tesseract OCR utility, in
;; order to use it from Emacs' native image-mode.  I created it
;; because I often open images in Emacs and I can't resist the urge to
;; edit the text I see.  After all, I'm on a text editor!
;;
;; For those who never heard the term, OCR (which means Optical
;; Character Recognition) refers to the process of converting images
;; of text to actual text.  So, if you have an image with text on it
;; (often the case for screenshots and the like), you can retrieve the
;; text and manipulate it.
;;
;; When you open an image on Emacs, run M-x image-to-text and a buffer
;; will pop up displaying its text.  If you want to analyze only part
;; of an image, instead call `image-crop' (by default bound to `i c'
;; in image-mode), select the desired zone, press RET to confirm, and
;; *then* run M-x image-to-text.

;;; Code:

(defgroup image-to-text nil
  "Convert images to text."
  :group 'external)

(defcustom image-to-text-tesseract-executable (executable-find "tesseract")
  "Path to the tesseract executable."
  :group 'tesseract
  :type 'string
  :risky t)

(defcustom image-to-text-default-lang "eng"
  "Default language used by tesseract."
  :type 'string)

(defcustom image-to-text-revert-crop-when-done t
  "Whether to revert `image-crop' operations after `image-to-text'.

By default, this is non-nil, and after running `image-to-text', the
original image is reverted.  This is so you don't accidentally save a
cropped image when you just wanted to focus in a part of it to do OCR
analysis.

If you really want to crop the image, save it first, then call
`image-to-text'."
  :type 'boolean)

(defvar image-to-text--current-cropped-image nil
  "Temporary file used to store a cropped image.")

(defvar-local image-to-text--source-image nil
  "Name of the source image buffer for a transcription.")

(defun image-to-text--prepare-buffer ()
  "Return a buffer where OCR transcription is to be put."
  (let* ((original-buffer (current-buffer))
         (file-name (file-name-nondirectory buffer-file-name))
         (buffer-name (format "*%s transcription*" file-name))
         (buffer-object (get-buffer-create buffer-name)))
    (with-current-buffer buffer-object
      (erase-buffer)
      (image-to-text-mode)
      (setq image-to-text--source-image original-buffer))
    (progn buffer-object)))

(defun image-to-text--image-to-temp-file ()
  "Write image in current buffer to a temporary file."
  (let ((file (make-temp-file "emacs-image-to-text-")))
    (write-region (point-min) (point-max) file)
    (setq image-to-text--current-cropped-image file)))

(defun image-to-text--cleanup ()
  "Delete leftover temporary files created by `image-to-text'."
  (when image-to-text--current-cropped-image
    (delete-file image-to-text--current-cropped-image)
    (setq image-to-text--current-cropped-image nil)))

(defun image-to-text--maybe-revert-crop ()
  "Maybe revert crop done in source image."
  (with-current-buffer image-to-text--source-image
    (when (and image-to-text-revert-crop-when-done (buffer-modified-p))
      (revert-buffer :ignore-auto :noconfirm :preserve-modes))))

(defun image-to-text-return-to-source ()
  "Pop to the image buffer associated with current transcription."
  (interactive)
  (unless (bufferp image-to-text--source-image)
    (user-error "Non-existent source image"))
  (unless (buffer-live-p image-to-text--source-image)
    (user-error "Source image killed"))
  (pop-to-buffer-same-window image-to-text--source-image))

;;;###autoload
(defun image-to-text (&optional pick-language)
  "Pop to a buffer showing an OCR transcription for current image.
By default, the language set in `image-to-text-default-lang' is used.
However, if PICK-LANGUAGE is non-nil (interactively, with a prefix
argument), prompt the user for it."
  (interactive "P")
  (unless image-to-text-tesseract-executable
    (user-error "Tesseract not found; is it installed?"))
  (unless (derived-mode-p 'image-mode)
    (user-error "You must open an image in order to run image-to-text"))
  (let ((lang (if (not pick-language)
                  image-to-text-default-lang
                (completing-read
                 "Lang: "
                 (cdr (process-lines image-to-text-tesseract-executable "--list-langs"))
                 nil t nil nil image-to-text-default-lang))))
    (message "Running OCR...")
    (let ((output-buffer (image-to-text--prepare-buffer))
          (source-image
           (if (buffer-modified-p)
               ;; the image was cropped, save it and use as input
               (image-to-text--image-to-temp-file)
             ;; otherwise, use as is
             buffer-file-name)))
      (unwind-protect
          (call-process
           "tesseract"
           ;; stdin/stdout/display
           source-image output-buffer nil
           ;; args
           "-" "-" "-l" lang "quiet")
        (image-to-text--cleanup))
      (pop-to-buffer-same-window output-buffer)
      (goto-char (point-min))
      (image-to-text--maybe-revert-crop)
      (message "Running OCR...done"))))

(defvar-keymap image-to-text-mode-map
  :doc "Keymap for buffers generated by `image-to-text'."
  "C-c C-c" #'image-to-text-return-to-source)

(define-derived-mode image-to-text-mode text-mode "OCR Transcript"
  "Major mode for viewing OCR transcriptions.")

(provide 'image-to-text)
;;; image-to-text.el ends here
