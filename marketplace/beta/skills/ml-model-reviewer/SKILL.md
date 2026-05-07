---
name: ml-model-reviewer
description: Review ML model training code, evaluation metrics, and feature engineering for internal product / domain models. Use when the user asks to review ML code, check model quality, audit training pipelines, validate model evaluation, or review ml-serving changes.
---

# ML Model Reviewer

Reviews machine learning code in your product / domain pipeline — training scripts, feature engineering, evaluation metrics, and model serving. Focused on `ml-serving` and `recommendation-api`.

## Prerequisites

- Access to the ML codebase (`ml-serving`, `recommendation-api`)
- Understanding of the model's purpose (classification, recommendation, NLP, etc.)

## Workflow

1. **Identify the ML components** in the change:
 ```bash
 git diff develop...HEAD --stat -- '*.py'
 git diff develop...HEAD -- '*.py' | head -500
 ```

 Categorize files:
 - **Training**: model definition, training loops, hyperparameters
 - **Feature engineering**: data preprocessing, feature extraction
 - **Evaluation**: metrics, validation, test sets
 - **Serving**: inference, API endpoints, model loading
 - **Data pipeline**: data loading, ETL, sampling

2. **Review training code**:

 ### Data Quality
 - [ ] Training/validation/test split is proper (no leakage between splits)
 - [ ] Data is shuffled before splitting (not time-sorted unless intentional)
 - [ ] Class imbalance is handled (oversampling, undersampling, class weights)
 - [ ] Null/missing values are handled explicitly
 - [ ] Data preprocessing is consistent between training and inference

 ### Model Architecture
 - [ ] Model complexity matches the problem (not over-engineered)
 - [ ] Hyperparameters are configurable (not hardcoded)
 - [ ] Random seeds are set for reproducibility
 - [ ] Model checkpointing is enabled for long training runs
 - [ ] GPU/CPU handling is explicit

 ### Training Process
 - [ ] Loss function is appropriate for the task
 - [ ] Learning rate schedule is reasonable
 - [ ] Early stopping is configured to prevent overfitting
 - [ ] Training metrics are logged (loss, accuracy per epoch)
 - [ ] Gradient clipping for transformer-based models

3. **Review feature engineering**:
 - [ ] Features are documented (what they represent, how they're computed)
 - [ ] Feature computation is deterministic
 - [ ] No target leakage (features that include the label)
 - [ ] Feature scaling/normalization is consistent between train and inference
 - [ ] Missing features are handled with sensible defaults
 - [ ] Feature importance is tracked

4. **Review evaluation**:
 - [ ] Metrics are appropriate for the task:

 | Task | Good Metrics | Avoid |
 |------|-------------|-------|
 | Classification | F1, precision, recall, AUC-ROC | Accuracy alone (misleading with imbalance) |
 | Recommendation | NDCG, MAP, recall@k, diversity | Accuracy |
 | NLP/extraction | Token-level F1, exact match | |
 | Regression | MAE, RMSE, R² | |

 - [ ] Evaluation uses held-out test set (not training data)
 - [ ] Cross-validation for small datasets
 - [ ] Baseline comparison (random, most-popular, previous model)
 - [ ] Evaluation on slices (by content type, customer segment, etc.)

5. **Review model serving** (inference code):
 - [ ] Model loading is done once at startup (not per-request)
 - [ ] Input validation before inference
 - [ ] Timeout handling for inference calls
 - [ ] Fallback strategy if model fails (default recommendations, cached results)
 - [ ] Model version is tracked and logged
 - [ ] Batch inference where possible for efficiency

6. **Check for common ML anti-patterns**:

 | Anti-Pattern | What to Look For | Fix |
 |-------------|-----------------|-----|
 | Data leakage | Test data used in training, future data in features | Strict temporal/random split |
 | Training-serving skew | Different preprocessing in train vs serve | Shared preprocessing pipeline |
 | Stale model | No retraining schedule | Add periodic retraining |
 | Silent failures | Model returns defaults without logging | Add monitoring, alerting |
 | Unbounded inference | No timeout on prediction calls | Add timeouts, circuit breakers |
 | Metric gaming | Optimizing proxy metric, not business metric | Align metrics with user value |

7. **Team-specific checks**:
 - Content classification models should handle multilingual content
 - Recommendation models should consider content recency and visitor signals
 - NLP models should work with varying content lengths (PDFs, short posts, videos)
 - Model artifacts should be stored in S3 with versioning
 - TensorFlow/PyTorch versions should align with the deployment environment

8. **Generate the review report**:

 ```markdown
 ## ML Code Review

 **Service**: <name>
 **Model Type**: Classification / Recommendation / NLP / Regression
 **Files Changed**: <count>

 ### Risk Assessment: LOW / MEDIUM / HIGH

 ### Data Quality
 - <findings>

 ### Model Architecture
 - <findings>

 ### Evaluation
 - <findings>

 ### Serving
 - <findings>

 ### Recommendations
 1. <prioritized suggestions>
 ```

## Rules

- Never approve ML code without proper evaluation metrics
- Data leakage is a CRITICAL issue — always check for it
- Model changes should include evaluation results showing improvement (or at least no regression)
- If evaluation metrics look too good (>99% accuracy), suspect data leakage
- Recommend A/B testing for any model change that affects user-facing recommendations
- Model reproducibility is essential — random seeds, pinned library versions, documented data
- Large model files (>.5GB) should not be committed to git — use S3/model registry
